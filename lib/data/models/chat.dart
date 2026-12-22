import 'dart:math' as math;

enum ChatRole {
  system,
  user,
  assistant,

  /// A tool's answer in a conversation sent to the server; the app's own
  /// chats keep it inside the reply (see `splitTools`).
  tool,
}

class ChatAttachment {
  const ChatAttachment({
    required this.name,
    required this.text,
    required this.sizeBytes,
  });

  final String name;

  /// Extracted text content, inlined into the prompt.
  final String text;
  final int sizeBytes;

  Map<String, dynamic> toJson() =>
      {'name': name, 'text': text, 'sizeBytes': sizeBytes};

  factory ChatAttachment.fromJson(Map<String, dynamic> json) => ChatAttachment(
        name: json['name'] as String,
        text: json['text'] as String? ?? '',
        sizeBytes: json['sizeBytes'] as int? ?? 0,
      );
}

/// Per-response generation statistics (mirrors the `usage` + `cortiq`
/// fields of the CMF server protocol).
class GenerationStats {
  const GenerationStats({
    required this.promptTokens,
    required this.completionTokens,
    required this.tokensPerSecond,
    required this.latencyMs,
    this.finishReason,
    this.taskUsed,
    this.recordId,
    this.audioSeconds,
    this.firstTokenMs,
    this.route,
    this.tools,
    this.cachedTokens = 0,
  });

  final int promptTokens;

  /// Of [promptTokens]: known from the turn before, not read again.
  final int cachedTokens;
  final int completionTokens;
  final double tokensPerSecond;
  final int latencyMs;
  final String? finishReason;
  final String? taskUsed;

  /// The lookup record that answered word for word (Embryo's `herbs`,
  /// `countries`, …), from the runtime's `x_cortiq_route`; null when the
  /// network generated the reply.
  final String? recordId;

  /// Length of the audio a speech-to-text reply was transcribed from.
  final double? audioSeconds;

  /// Until the first token: reading the prompt, and choosing who answers.
  final int? firstTokenMs;

  /// Who answered, when the file's router chose: a task's name (`tools`) or
  /// `backbone`, the core (`x_cortiq_route` of the runtime).
  final Map<String, dynamic>? route;

  /// What the runtime's own tools did: `calls`, `transcript` and `text`, the
  /// last answer alone. Not stored with the chat: the reply has it all.
  final Map<String, dynamic>? tools;

  /// Tokens a second while answering, without the time to read the prompt;
  /// [tokensPerSecond] counts both.
  double get decodeTokensPerSecond {
    final first = firstTokenMs;
    if (first == null || completionTokens < 2 || latencyMs <= first) {
      return tokensPerSecond;
    }
    return (completionTokens - 1) * 1000 / (latencyMs - first);
  }

  int get totalTokens => promptTokens + completionTokens;

  Map<String, dynamic> toJson() => {
        'promptTokens': promptTokens,
        'completionTokens': completionTokens,
        'tokensPerSecond': tokensPerSecond,
        'latencyMs': latencyMs,
        'finishReason': finishReason,
        'taskUsed': taskUsed,
        if (recordId != null) 'recordId': recordId,
        if (audioSeconds != null) 'audioSeconds': audioSeconds,
        if (firstTokenMs != null) 'firstTokenMs': firstTokenMs,
        if (route != null) 'route': route,
      };

  factory GenerationStats.fromJson(Map<String, dynamic> json) =>
      GenerationStats(
        promptTokens: json['promptTokens'] as int? ?? 0,
        completionTokens: json['completionTokens'] as int? ?? 0,
        tokensPerSecond: (json['tokensPerSecond'] as num?)?.toDouble() ?? 0,
        latencyMs: json['latencyMs'] as int? ?? 0,
        finishReason: json['finishReason'] as String?,
        taskUsed: json['taskUsed'] as String?,
        recordId: json['recordId'] as String?,
        audioSeconds: (json['audioSeconds'] as num?)?.toDouble(),
        firstTokenMs: json['firstTokenMs'] as int?,
        route: (json['route'] as Map?)?.cast<String, dynamic>(),
      );
}

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.content,
    this.attachments = const [],
    this.stats,
    this.error,
    this.reported = false,
  });

  final ChatRole role;
  final String content;
  final List<ChatAttachment> attachments;
  final GenerationStats? stats;
  final String? error;

  /// The user reported this AI reply; the chat shows it collapsed.
  final bool reported;

  ChatMessage copyWith({
    String? content,
    GenerationStats? stats,
    String? error,
    bool? reported,
  }) =>
      ChatMessage(
        role: role,
        content: content ?? this.content,
        attachments: attachments,
        stats: stats ?? this.stats,
        error: error ?? this.error,
        reported: reported ?? this.reported,
      );

  Map<String, dynamic> toJson() => {
        'role': role.name,
        'content': content,
        if (attachments.isNotEmpty)
          'attachments': attachments.map((a) => a.toJson()).toList(),
        if (stats != null) 'stats': stats!.toJson(),
        if (error != null) 'error': error,
        if (reported) 'reported': true,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        role: ChatRole.values.firstWhere(
          (r) => r.name == json['role'],
          orElse: () => ChatRole.user,
        ),
        content: json['content'] as String? ?? '',
        attachments: (json['attachments'] as List?)
                ?.map((a) =>
                    ChatAttachment.fromJson(a as Map<String, dynamic>))
                .toList() ??
            const [],
        stats: json['stats'] == null
            ? null
            : GenerationStats.fromJson(json['stats'] as Map<String, dynamic>),
        error: json['error'] as String?,
        reported: json['reported'] as bool? ?? false,
      );
}

class ChatSession {
  ChatSession({
    required this.id,
    required this.createdAt,
    this.title,
    List<ChatMessage>? messages,
  }) : messages = messages ?? [];

  final String id;
  final DateTime createdAt;
  String? title;
  final List<ChatMessage> messages;

  String displayTitle() {
    if (title != null && title!.isNotEmpty) return title!;
    final firstUser = messages.where((m) => m.role == ChatRole.user);
    if (firstUser.isEmpty) return '';
    final t = firstUser.first.content.trim().replaceAll('\n', ' ');
    return t.substring(0, math.min(48, t.length));
  }

  int get totalPromptTokens => messages
      .map((m) => m.stats?.promptTokens ?? 0)
      .fold(0, (a, b) => a + b);
  int get totalCompletionTokens => messages
      .map((m) => m.stats?.completionTokens ?? 0)
      .fold(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'title': title,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatSession.fromJson(Map<String, dynamic> json) => ChatSession(
        id: json['id'] as String,
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
                DateTime.now(),
        title: json['title'] as String?,
        messages: (json['messages'] as List?)
                ?.map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
                .toList() ??
            [],
      );
}

/// The message with its attachments as the model reads it. One table alone
/// goes in bare: question, empty line, rows. Embryo's table memory answers it
/// in this form only.
String withAttachments(ChatMessage m) {
  final files = m.attachments;
  final table = RegExp(r'\.(csv|tsv)$', caseSensitive: false);
  if (files.length == 1 && table.hasMatch(files.single.name)) {
    return '${m.content.trim()}\n\n${files.single.text.trim()}';
  }
  final framed = files.map(
    (a) => '--- ${a.name} ---\n${a.text}\n--- end of ${a.name} ---',
  );
  return [m.content, ...framed].join('\n\n');
}
