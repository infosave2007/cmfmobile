import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/util/formats.dart';
import '../../core/util/plain_math.dart';
import '../../core/util/reasoning.dart';
import '../../core/util/tool_steps.dart';
import '../../core/util/wav.dart';
import '../../core/util/ready_questions.dart';
import '../../data/models/chat.dart';
import '../../data/models/companion.dart';
import '../../data/models/model_memory.dart';
import '../../l10n/app_localizations.dart';
import 'memory_hint.dart';
import 'memory_screen.dart';
import 'model_picker_sheet.dart';
import 'report_sheet.dart';
import 'sessions_sheet.dart';

const _attachmentTextLimit = 512 * 1024; // bytes of extracted text
const _audioFileLimit = 64 * 1024 * 1024; // bytes of WAV (~35 min at 16 kHz)
const _recordingLimit = Duration(seconds: 60);

/// Clips shorter than this are padded with silence before transcription:
/// Whisper loops or invents words on a few seconds of audio, and a padded
/// clip still runs in a fraction of a full 30 s window on a phone.
const _minClipSeconds = 10.0;

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatAttachment> _pending = [];

  // Dictation (speech-to-text models only).
  AudioRecorder? _recorder;
  Timer? _recordTimer;
  DateTime? _recordStarted;
  int _recordSeconds = 0;
  bool get _recording => _recordStarted != null;

  @override
  void dispose() {
    _recordTimer?.cancel();
    final recorder = _recorder;
    if (recorder != null) {
      // Drop an unfinished recording and release the microphone.
      unawaited(recorder.cancel().then((_) => recorder.dispose()));
    }
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _speechLanguage => Localizations.localeOf(context).languageCode;

  Future<void> _startRecording() async {
    final l = AppLocalizations.of(context);
    if (_recording || ref.read(chatControllerProvider).generating) return;
    final recorder = _recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) {
      if (mounted) _snack(l.chatMicDenied);
      return;
    }
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/dictation-${DateTime.now().millisecondsSinceEpoch}.wav';
    // 16 kHz mono PCM is what Whisper hears; recording it directly saves the
    // engine a resample.
    try {
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );
    } catch (e) {
      // No microphone (the manifest marks it optional), or the platform
      // refused the recorder: say so instead of a silent dead button.
      if (mounted) _snack(cleanEngineError(e.toString()));
      return;
    }
    if (!mounted) return;
    setState(() {
      _recordStarted = DateTime.now();
      _recordSeconds = 0;
    });
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final started = _recordStarted;
      if (started == null) return;
      final elapsed = DateTime.now().difference(started);
      setState(() => _recordSeconds = elapsed.inSeconds);
      if (elapsed >= _recordingLimit) _stopRecording();
    });
  }

  Future<void> _stopRecording() async {
    final l = AppLocalizations.of(context);
    final recorder = _recorder;
    if (!_recording || recorder == null) return;
    _recordTimer?.cancel();
    _recordTimer = null;
    setState(() => _recordStarted = null);
    final path = await recorder.stop();
    if (path == null || !mounted) return;
    final file = File(path);
    final bytes = await file.readAsBytes();
    // The note runs from tap to tap; only the speech in between matters.
    final clip = trimWavSilence(bytes);
    final info = parseWav(clip);
    if (info == null || info.seconds < 0.5) {
      _snack(l.chatRecordingTooShort);
      unawaited(file.delete().catchError((_) => file));
      return;
    }
    await _transcribeFile(
      file,
      bytes,
      clip,
      info,
      label: l.chatVoiceNote(info.seconds.round().toString()),
      deleteAfter: true,
    );
  }

  /// Transcribes a WAV the user picked (speech models take audio, not text).
  Future<void> _attachAudio() async {
    final l = AppLocalizations.of(context);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['wav'],
    );
    final picked = result?.files.firstOrNull;
    final path = picked?.path;
    if (picked == null || path == null || !mounted) return;
    if (picked.size > _audioFileLimit) {
      _snack(l.chatAttachmentTooLarge(formatBytes(_audioFileLimit)));
      return;
    }
    final file = File(path);
    final bytes = await file.readAsBytes();
    if (parseWav(bytes) == null) {
      if (mounted) _snack(l.chatAudioUnreadable);
      return;
    }
    final clip = trimWavSilence(bytes);
    final info = parseWav(clip);
    if (info == null || info.seconds <= 0) {
      if (mounted) _snack(l.chatAudioUnreadable);
      return;
    }
    await _transcribeFile(file, bytes, clip, info, label: picked.name);
  }

  /// Runs [clip] (what [file] holds, [original], with its silence cut)
  /// through the speech model, padded to [_minClipSeconds] first when it is
  /// shorter. A clip that differs from the file goes through a temporary
  /// copy, deleted after the run; a picked file is left as it was.
  Future<void> _transcribeFile(
    File file,
    Uint8List original,
    Uint8List clip,
    WavInfo info, {
    required String label,
    bool deleteAfter = false,
  }) async {
    var path = file.path;
    final prepared = info.seconds < _minClipSeconds
        ? padWavToSeconds(clip, _minClipSeconds)
        : clip;
    if (!identical(prepared, original)) {
      final dir = await getTemporaryDirectory();
      path = '${dir.path}/clip-${DateTime.now().millisecondsSinceEpoch}.wav';
      await File(path).writeAsBytes(prepared, flush: true);
      if (deleteAfter) unawaited(file.delete().catchError((_) => file));
      deleteAfter = true;
    }
    if (!mounted) return;
    await ref
        .read(chatControllerProvider.notifier)
        .transcribeVoice(
          path,
          label: label,
          audioSeconds: info.seconds,
          language: _speechLanguage,
          deleteAfter: deleteAfter,
        );
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty && _pending.isEmpty) return;
    ref
        .read(chatControllerProvider.notifier)
        .send(text, List.of(_pending));
    _input.clear();
    setState(() => _pending.clear());
  }

  Future<void> _attach() async {
    final l = AppLocalizations.of(context);
    final engineState = ref.read(engineControllerProvider);
    final meta = engineState.loadedModel?.meta;
    if (meta == null || !meta.supportsAttachments) {
      _snack(l.chatAttachmentsNotSupported);
      return;
    }
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'txt', 'md', 'markdown', 'json', 'csv', 'log', 'xml', 'html', 'yaml',
        'yml', 'toml', 'dart', 'py', 'js', 'ts', 'java', 'kt', 'swift', 'c',
        'h', 'cpp', 'rs', 'go', 'sql', 'sh',
      ],
      withData: true,
    );
    final file = result?.files.firstOrNull;
    if (file == null || !mounted) return;
    final bytes = file.bytes;
    if (bytes == null) return;
    if (bytes.length > _attachmentTextLimit) {
      _snack(AppLocalizations.of(context)
          .chatAttachmentTooLarge(formatBytes(_attachmentTextLimit)));
      return;
    }
    String text;
    try {
      text = utf8.decode(bytes);
      if (text.contains('\x00')) throw const FormatException();
    } catch (_) {
      _snack(AppLocalizations.of(context).chatAttachmentUnreadable);
      return;
    }
    setState(() => _pending.add(ChatAttachment(
          name: file.name,
          text: text,
          sizeBytes: bytes.length,
        )));
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final chat = ref.watch(chatControllerProvider);
    final engineState = ref.watch(engineControllerProvider);
    final isDemo = ref.watch(isDemoEngineProvider);
    final session = chat.current;
    final messages = session?.messages ?? const <ChatMessage>[];
    final hasModel = engineState.loadedModel != null && !engineState.isLoading;
    final isSpeech =
        hasModel && engineState.loadedModel?.meta?.isSpeechToText == true;

    return Scaffold(
      appBar: AppBar(
        title: _ModelChip(
          engineState: engineState,
          isDemo: isDemo,
          onTap: () => showModelPickerSheet(context, ref),
        ),
        actions: [
          if (engineState.memory != null)
            IconButton(
              tooltip: l.memoryTitle,
              icon: const Icon(Icons.menu_book_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const MemoryScreen()),
              ),
            ),
          IconButton(
            tooltip: l.chatNewChat,
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () =>
                ref.read(chatControllerProvider.notifier).newSession(),
          ),
          IconButton(
            tooltip: l.chatSessions,
            icon: const Icon(Icons.history),
            onPressed: () => showSessionsSheet(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          if (isDemo && hasModel)
            MaterialBanner(
              dividerColor: Colors.transparent,
              leading: const Icon(Icons.science_outlined),
              content: Text(l.chatDemoBanner,
                  style: Theme.of(context).textTheme.bodySmall),
              actions: const [SizedBox.shrink()],
            ),
          Expanded(
            child: messages.isEmpty
                ? _EmptyState(
                    hasModel: hasModel,
                    speech: isSpeech,
                    onSuggestion: (s) => _input.text = s,
                  )
                : ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    itemCount: messages.length,
                    itemBuilder: (context, i) {
                      final index = messages.length - 1 - i;
                      final msg = messages[index];
                      final isLast = i == 0;
                      return _MessageBubble(
                        key: ValueKey('${session!.id}:$index'),
                        message: msg,
                        question: index > 0 &&
                                messages[index - 1].role == ChatRole.user
                            ? messages[index - 1]
                            : null,
                        isLast: isLast,
                        index: index,
                        sessionId: session.id,
                        generating: chat.generating && isLast,
                        onRegenerate: isLast &&
                                msg.role == ChatRole.assistant &&
                                !chat.generating &&
                                !isSpeech
                            ? () => ref
                                .read(chatControllerProvider.notifier)
                                .regenerate()
                            : null,
                      );
                    },
                  ),
          ),
          if (isSpeech)
            _SpeechBar(
              recording: _recording,
              recordSeconds: _recordSeconds,
              transcribing: chat.generating,
              onAttach: _attachAudio,
              onRecord: _startRecording,
              onStopRecording: _stopRecording,
            )
          else
            _InputBar(
              controller: _input,
              attachments: _pending,
              generating: chat.generating,
              enabled: hasModel,
              onAttach: _attach,
              onRemoveAttachment: (a) => setState(() => _pending.remove(a)),
              onSend: _send,
              onStop: () => ref.read(chatControllerProvider.notifier).stop(),
            ),
        ],
      ),
    );
  }
}

class _ModelChip extends ConsumerWidget {
  const _ModelChip({
    required this.engineState,
    required this.isDemo,
    required this.onTap,
  });

  final EngineState engineState;
  final bool isDemo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final model = engineState.loadedModel;

    final String label;
    if (engineState.isLoading) {
      label = l.chatModelLoading;
    } else if (model != null) {
      label = model.id;
    } else {
      label = l.chatModelPickerTitle;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (engineState.isLoading)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(
                model != null ? Icons.memory : Icons.expand_more,
                size: 18,
                color: model != null ? scheme.primary : null,
              ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            if (isDemo && model != null) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(l.chatDemoBadge,
                    style: TextStyle(
                        fontSize: 10, color: scheme.onTertiaryContainer)),
              ),
            ],
            const Icon(Icons.arrow_drop_down, size: 20),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends ConsumerWidget {
  const _EmptyState({
    required this.hasModel,
    required this.onSuggestion,
    this.speech = false,
  });

  final bool hasModel;
  final ValueChanged<String> onSuggestion;

  /// A speech-to-text model is loaded: no text suggestions, a mic hint.
  final bool speech;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    // A file that reads tables offers one it knows: nobody would guess.
    final memory = ref.watch(engineControllerProvider.select((s) => s.memory));
    final example = memory == null || !memory.tables
        ? null
        : _tableExample(memory, Localizations.localeOf(context).languageCode);
    final embryo = ref.watch(
      engineControllerProvider.select(
        (s) => s.memory != null && s.loadedModel?.meta?.isEmbryo == true,
      ),
    );
    // Centred when there is room, scrollable when there is not. The keyboard
    // takes about half a phone's height, and a plain Center can only overflow:
    // the suggestion chips were being cut off with nothing to scroll.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - 64).clamp(0, double.infinity),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  !hasModel
                      ? Icons.download_outlined
                      : speech
                      ? Icons.mic_outlined
                      : Icons.auto_awesome,
                  size: 32,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                hasModel ? l.chatEmptyTitle : l.chatNoModelTitle,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                !hasModel
                    ? l.chatNoModelBody
                    : speech
                    ? l.chatSpeechHint
                    : l.chatEmptyBody,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (speech)
                const SizedBox.shrink()
              else if (!hasModel)
                FilledButton.icon(
                  icon: const Icon(Icons.layers_outlined),
                  label: Text(l.chatGoToModels),
                  onPressed: () =>
                      ref.read(shellIndexProvider.notifier).select(1),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final s in [
                      ?example,
                      if (embryo)
                        ...firstQuestions(
                          Localizations.localeOf(context).languageCode,
                        )
                      else ...[
                        l.chatSuggestion1,
                        l.chatSuggestion2,
                        l.chatSuggestion3,
                      ],
                    ])
                      _QuestionButton(
                        // A table goes along unseen: its question is enough.
                        s.split('\n').first,
                        onPressed: () => onSuggestion(s),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A question to tap. It looks like a chip and grows with a long text, which
/// a chip cuts at the first line.
class _QuestionButton extends StatelessWidget {
  const _QuestionButton(this.text, {required this.onPressed});

  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(fontSize: 12),
      ),
      onPressed: onPressed,
      child: Text(text),
    );
  }
}

/// The questions a ready answer invites to, a tap away.
class _NextQuestions extends ConsumerWidget {
  const _NextQuestions(this.questions);

  final List<String> questions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (questions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 2),
      child: Wrap(
        spacing: 8,
        children: [
          for (final q in questions)
            _QuestionButton(
              q,
              onPressed: () =>
                  ref.read(chatControllerProvider.notifier).send(q, const []),
            ),
        ],
      ),
    );
  }
}

/// A question about the first table of [memory] with a small table to paste,
/// for the languages the memory reads. Null when there is none to show.
String? _tableExample(ModelMemory memory, String language) {
  const question = {
    'en': 'Which school has the most pupils in total?',
    'ru': 'В какой школе больше всего учеников?',
  };
  const table = 'id,classes,pupils_per_class\nNorth,24,22\nRiver,18,27\nHill,30,19';
  return memory.schemaFor(tableColumns(table)) == null
      ? null
      : '${question[language] ?? question['en']}\n\n$table';
}

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    this.question,
    this.isLast = false,
    required this.index,
    required this.sessionId,
    required this.generating,
    this.onRegenerate,
  });

  final ChatMessage message;

  /// The user turn before a reply.
  final ChatMessage? question;
  final bool isLast;
  final int index;
  final String sessionId;
  final bool generating;
  final VoidCallback? onRegenerate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isUser = message.role == ChatRole.user;
    // Only the actively generating bubble subscribes to per-token updates;
    // it renders plain text while streaming (markdown is parsed once, when
    // the reply lands in the session on completion).
    final streamText = generating && !isUser
        ? ref.watch(streamingReplyProvider.select(
            (s) => s != null && s.sessionId == sessionId ? s.text : null))
        : null;
    final content = streamText ?? message.content;
    // Every finished AI reply can be reported (Google Play's AI-generated
    // content policy); a reported one keeps the flag, filled.
    final canReport = !isUser && !generating && message.content.isNotEmpty;

    final bubble = Container(
      constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.86),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isUser ? scheme.primaryContainer : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(isUser ? 16 : 4),
          bottomRight: Radius.circular(isUser ? 4 : 16),
        ),
        border: isUser
            ? null
            : Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.attachments.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final a in message.attachments)
                    Chip(
                      avatar: const Icon(Icons.description_outlined, size: 14),
                      label: Text(a.name,
                          style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize:
                          MaterialTapTargetSize.shrinkWrap,
                    ),
                ],
              ),
            ),
          if (content.isEmpty && generating)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (isUser)
            SelectableText(message.content)
          else if (streamText != null)
            _StreamingReply(text: streamText)
          else if (message.reported)
            _ReportedReply(content: message.content)
          else if (MemoryReply.of(message.stats?.route) != null ||
              isReadyAnswer(message.stats?.recordId))
            // Word for word from the file, line breaks included.
            SelectableText(message.content)
          else
            _AssistantReply(content: message.content),
          if (message.error != null)
            _ErrorNote(error: message.error!),
        ],
      ),
    );

    return Column(
      crossAxisAlignment:
          isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Align(
          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: bubble,
        ),
        if (!isUser && !generating && question != null)
          MemoryHint(reply: message, question: question!, isLast: isLast),
        if (!isUser && !generating && isLast && message.stats?.recordId != null)
          _NextQuestions(
            readyQuestions(message.stats!.recordId!, message.content),
          ),
        if (!isUser &&
            (message.stats != null || onRegenerate != null || canReport))
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (message.stats != null)
                  // Flexible: a long line (a record label, a clip length)
                  // wraps under the bubble instead of overflowing the row.
                  Flexible(child: _StatsLine(stats: message.stats!)),
                IconButton(
                  icon: const Icon(Icons.copy, size: 15),
                  visualDensity: VisualDensity.compact,
                  tooltip: l.actionCopy,
                  onPressed: () {
                    // The answer, not the model's reasoning above it.
                    final answer = replyAnswer(message.content);
                    Clipboard.setData(ClipboardData(
                        text: answer.trim().isEmpty ? message.content : answer));
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l.copiedToClipboard)));
                  },
                ),
                if (onRegenerate != null)
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 16),
                    visualDensity: VisualDensity.compact,
                    tooltip: l.chatRegenerate,
                    onPressed: onRegenerate,
                  ),
                if (canReport)
                  IconButton(
                    key: Key('report-$index'),
                    icon: Icon(
                      message.reported ? Icons.flag : Icons.flag_outlined,
                      size: 16,
                    ),
                    visualDensity: VisualDensity.compact,
                    tooltip: message.reported ? l.reportedReplyHidden : l.chatReport,
                    onPressed: message.reported
                        ? null
                        : () => showReportSheet(context, ref,
                            sessionId: sessionId, index: index),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A reply the user reported: collapsed to a note, with a toggle to read it.
class _ReportedReply extends StatefulWidget {
  const _ReportedReply({required this.content});

  final String content;

  @override
  State<_ReportedReply> createState() => _ReportedReplyState();
}

class _ReportedReplyState extends State<_ReportedReply> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.flag, size: 16, color: scheme.error),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                l.reportedReplyHidden,
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
          onPressed: () => setState(() => _shown = !_shown),
          child: Text(_shown ? l.reportedReplyHide : l.reportedReplyShow),
        ),
        if (_shown) _AssistantReply(content: widget.content),
      ],
    );
  }
}

/// A finished assistant reply: the answer as markdown, with the model's
/// reasoning — everything before `</think>` — folded into a section above
/// it instead of printed as part of the answer (see `splitReasoning`).
class _AssistantReply extends StatelessWidget {
  const _AssistantReply({required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final parts = splitReasoning(content);
    final tools = splitTools(parts.answer);
    if (parts.reasoning == null && tools.steps.isEmpty) {
      return MarkdownBody(data: plainMath(parts.answer), selectable: true);
    }
    final hasAnswer = tools.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // A reply that is all reasoning (the token limit hit before the
        // answer) opens it: otherwise the bubble would look empty.
        if (parts.reasoning != null)
          _ReasoningSection(
              text: parts.reasoning!,
              initiallyExpanded: !hasAnswer && tools.steps.isEmpty),
        for (final step in tools.steps) _ToolStepRow(step: step),
        if (hasAnswer) MarkdownBody(data: plainMath(tools.text), selectable: true),
      ],
    );
  }
}

/// The reply being generated. While a `<think>` block is open it shows
/// "Thinking…" instead of the stream of reasoning; once the block closes
/// the reasoning folds away and the answer streams in under it.
class _StreamingReply extends StatelessWidget {
  const _StreamingReply({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final parts = splitReasoning(text);
    if (parts.thinking) {
      final scheme = Theme.of(context).colorScheme;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text(
            AppLocalizations.of(context).chatThinking,
            style: TextStyle(
              fontStyle: FontStyle.italic,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }
    final tools = splitTools(parts.answer);
    if (parts.reasoning == null && tools.steps.isEmpty && !tools.open) {
      return Text(plainMath(parts.answer));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (parts.reasoning != null) _ReasoningSection(text: parts.reasoning!),
        for (final step in tools.steps) _ToolStepRow(step: step),
        if (tools.text.isNotEmpty) Text(plainMath(tools.text)),
      ],
    );
  }
}

/// One tool call of a reply: what was asked and what came back. The runtime
/// runs `calc` and `table`; another call is the model's wish, shown as such.
class _ToolStepRow extends StatelessWidget {
  const _ToolStepRow({required this.step});

  final ToolStep step;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final result = step.result;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            switch (step.name) {
              'calc' => Icons.calculate_outlined,
              'table' => Icons.table_chart_outlined,
              _ => Icons.build_outlined,
            },
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: SelectableText(
              result != null
                  ? '${step.name}: ${step.summary} → $result'
                  : '${step.name}: ${step.summary}\n'
                        '${AppLocalizations.of(context).toolNotRun}',
              style: AppTheme.mono(context,
                  size: 12, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// The model's reasoning, collapsed behind a "Reasoning" toggle.
class _ReasoningSection extends StatefulWidget {
  const _ReasoningSection({required this.text, this.initiallyExpanded = false});

  final String text;
  final bool initiallyExpanded;

  @override
  State<_ReasoningSection> createState() => _ReasoningSectionState();
}

class _ReasoningSectionState extends State<_ReasoningSection> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant, fontSize: 13);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.psychology_outlined,
                      size: 16, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(AppLocalizations.of(context).chatReasoning,
                      style: muted),
                  Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                      size: 18, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
          if (_expanded)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 2),
              padding: const EdgeInsets.only(left: 10),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: scheme.outlineVariant, width: 2),
                ),
              ),
              child: SelectableText(widget.text, style: muted),
            ),
        ],
      ),
    );
  }
}

/// A failed reply, said in the user's language.
///
/// When the split is on, the interesting failure is not "generation failed"
/// but "the desktop went away" — and the only thing the user can do about it
/// from here is move the work back to this device. So that is the button.
/// It is never done automatically: the desktop was chosen deliberately, and
/// quietly moving a conversation onto the phone would change both where the
/// data goes and how fast it comes back.
class _ErrorNote extends ConsumerWidget {
  const _ErrorNote({required this.error});

  final String error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final peerActive = ref.watch(
        companionControllerProvider.select((s) => s.role == CompanionRole.desktop));
    final failure = peerActive ? classifyPeerFailure(error) : null;

    final headline = switch (failure) {
      PeerFailure.unreachable => l.companionPeerUnreachable,
      PeerFailure.wireVersion => l.companionPeerWireVersion,
      PeerFailure.modelMismatch => l.companionPeerModelMismatch,
      PeerFailure.other => l.companionPeerFailed,
      null => '${l.chatGenerationError}: ${cleanEngineError(error)}',
    };

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 14, color: scheme.error),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  headline,
                  style: TextStyle(fontSize: 12, color: scheme.error),
                ),
              ),
            ],
          ),
          if (failure != null) ...[
            const SizedBox(height: 6),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 12),
              ),
              icon: const Icon(Icons.smartphone, size: 16),
              label: Text(l.chatComputeHere),
              onPressed: () => ref
                  .read(chatControllerProvider.notifier)
                  .computeHereAndRetry(),
            ),
            // The runtime's own words stay available, just demoted: they name
            // the address and the errno, which is what a bug report needs.
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                cleanEngineError(error),
                style: TextStyle(
                    fontSize: 10, color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatsLine extends StatelessWidget {
  const _StatsLine({required this.stats});

  final GenerationStats stats;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final style = AppTheme.mono(context,
        size: 11, color: scheme.onSurfaceVariant);
    final audio = stats.audioSeconds;
    final parts = audio != null
        // A transcript: the clip length says more than token counts.
        ? [
            '${(stats.latencyMs / 1000).toStringAsFixed(1)}s',
            l.statsAudio(audio.toStringAsFixed(audio < 10 ? 1 : 0)),
          ]
        : stats.recordId != null
        // The reply came word for word from a lookup record (Embryo): no
        // tokens were generated, so the rate would only read 0.
        ? [
            '${(stats.latencyMs / 1000).toStringAsFixed(1)}s',
            '↑${formatCount(stats.promptTokens)}',
            switch (stats.recordId) {
              'portable_card' => l.statsCard,
              'field_card' => l.statsTable,
              'field_blocked' => l.statsNoAnswer,
              final id when isReadyAnswer(id) => l.statsCard,
              final id => l.statsRecord(id!),
            },
          ]
        : [
            '${(stats.latencyMs / 1000).toStringAsFixed(1)}s',
            '↑${formatCount(stats.promptTokens)}',
            '↓${formatCount(stats.completionTokens)}',
            // The speed of writing; reading a long prompt is its own number.
            l.statsTokensPerSecond(
                stats.decodeTokensPerSecond.toStringAsFixed(1)),
            if ((stats.firstTokenMs ?? 0) >= 1000)
              l.statsFirstToken(
                  (stats.firstTokenMs! / 1000).toStringAsFixed(1)),
            if (stats.finishReason == 'length') l.statsFinishLength,
          ];
    return Text(parts.join(' · '), style: style);
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.attachments,
    required this.generating,
    required this.enabled,
    required this.onAttach,
    required this.onRemoveAttachment,
    required this.onSend,
    required this.onStop,
  });

  final TextEditingController controller;
  final List<ChatAttachment> attachments;
  final bool generating;
  final bool enabled;
  final VoidCallback onAttach;
  final ValueChanged<ChatAttachment> onRemoveAttachment;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          border: Border(
            top: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.3)),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (attachments.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final a in attachments)
                        InputChip(
                          avatar: const Icon(Icons.description_outlined,
                              size: 14),
                          label: Text(
                              '${a.name} · ${formatBytes(a.sizeBytes)}',
                              style: const TextStyle(fontSize: 11)),
                          onDeleted: () => onRemoveAttachment(a),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  icon: const Icon(Icons.attach_file),
                  tooltip: l.chatAttachDocument,
                  onPressed: enabled && !generating ? onAttach : null,
                ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    enabled: enabled && !generating,
                    minLines: 1,
                    maxLines: 6,
                    textInputAction: TextInputAction.newline,
                    decoration:
                        InputDecoration(hintText: l.chatInputHint),
                  ),
                ),
                const SizedBox(width: 6),
                generating
                    ? IconButton.filledTonal(
                        icon: const Icon(Icons.stop),
                        tooltip: l.chatStop,
                        onPressed: onStop,
                      )
                    : IconButton.filled(
                        icon: const Icon(Icons.arrow_upward),
                        tooltip: l.chatSend,
                        onPressed: enabled ? onSend : null,
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The composer for a speech-to-text model: a microphone instead of a text
/// field. Tap to record, tap again to stop; the transcript arrives as the
/// reply. The clip button transcribes a WAV file instead.
class _SpeechBar extends StatelessWidget {
  const _SpeechBar({
    required this.recording,
    required this.recordSeconds,
    required this.transcribing,
    required this.onAttach,
    required this.onRecord,
    required this.onStopRecording,
  });

  final bool recording;
  final int recordSeconds;
  final bool transcribing;
  final VoidCallback onAttach;
  final VoidCallback onRecord;
  final VoidCallback onStopRecording;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final String status;
    if (recording) {
      status = l.chatRecording(recordSeconds.toString());
    } else if (transcribing) {
      status = l.chatTranscribing;
    } else {
      status = l.chatSpeechHint;
    }
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          border: Border(
            top: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.3)),
          ),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.audio_file_outlined),
              tooltip: l.chatAttachAudio,
              onPressed: recording || transcribing ? null : onAttach,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    if (recording)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(
                          Icons.fiber_manual_record,
                          size: 12,
                          color: scheme.error,
                        ),
                      )
                    else if (transcribing)
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        status,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (recording)
              IconButton.filled(
                icon: const Icon(Icons.stop),
                tooltip: l.chatRecordStop,
                style: IconButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                ),
                onPressed: onStopRecording,
              )
            else
              IconButton.filled(
                icon: const Icon(Icons.mic),
                tooltip: l.chatRecordStart,
                onPressed: transcribing ? null : onRecord,
              ),
          ],
        ),
      ),
    );
  }
}
