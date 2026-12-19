import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/model_memory.dart';
import '../../l10n/app_localizations.dart';
import 'memory_screen.dart';

/// One lesson: a question, its table and the answer the person agrees with.
/// The order is the memory's own — a preview, the person's yes, then the
/// lesson and the save. Pops `true` once it is in the file.
class LessonScreen extends ConsumerStatefulWidget {
  const LessonScreen({super.key, this.question = '', this.table = ''});

  final String question;
  final String table;

  @override
  ConsumerState<LessonScreen> createState() => _LessonScreenState();
}

/// The four names of a table in one language.
class _Names {
  final entity = TextEditingController();
  final a = TextEditingController();
  final b = TextEditingController();
  final mul = TextEditingController();

  List<TextEditingController> get all => [entity, a, b, mul];

  bool get complete =>
      all.every((c) => c.text.trim().isNotEmpty) &&
      all.map((c) => c.text.trim().toLowerCase()).toSet().length == 4;

  MemoryLabels get labels => MemoryLabels(
    entity: entity.text.trim(),
    a: a.text.trim(),
    b: b.text.trim(),
    mul: mul.text.trim(),
  );

  void dispose() {
    for (final c in all) {
      c.dispose();
    }
  }
}

class _LessonScreenState extends ConsumerState<LessonScreen> {
  late final _question = TextEditingController(text: widget.question);
  late final _table = TextEditingController(text: widget.table);
  final _en = _Names();
  final _ru = _Names();

  /// The second column counts the groups and the first is per group.
  bool _swapped = false;
  bool _busy = false;
  String? _note;

  /// The schema and the runtime's reading of the question, until an edit.
  MemorySchema? _schema;
  Map<String, dynamic>? _preview;

  @override
  void dispose() {
    _question.dispose();
    _table.dispose();
    _en.dispose();
    _ru.dispose();
    super.dispose();
  }

  /// The table as the runtime wants it: commas, no spaces around them.
  String get _csv => [
    for (final line in _table.text.trim().split(RegExp(r'\r?\n')))
      if (line.trim().isNotEmpty)
        line.split(RegExp('[,\t]')).map((c) => c.trim()).join(','),
  ].join('\n');

  bool get _tableReady => isTeachableTable(_csv);

  List<String> get _columns {
    final columns = [
      for (final c in tableColumns(_csv))
        if (c != 'id') c,
    ];
    return _swapped ? columns.reversed.toList() : columns;
  }

  MemorySchema? _known(ModelMemory? memory) =>
      _tableReady ? memory?.schemaFor(tableColumns(_csv)) : null;

  void _edited() => setState(() {
    _preview = null;
    _note = null;
  });

  MemorySchema _newSchema(ModelMemory? memory) {
    var base = _en.entity.text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^[_0-9]+|_+$'), '');
    if (base.isEmpty) base = 'table';
    if (base.length > 48) base = base.substring(0, 48);
    final taken = {
      for (final m in memory?.methods ?? const <MemoryMethod>[])
        if (m.schema.project == ownProject) m.schema.topic,
    };
    var topic = base;
    for (var i = 2; taken.contains(topic); i++) {
      topic = '${base}_$i';
    }
    return MemorySchema(
      project: ownProject,
      topic: topic,
      a: _columns[0],
      b: _columns[1],
      en: _en.labels,
      ru: _ru.labels,
    );
  }

  Future<void> _check() async {
    final l = AppLocalizations.of(context);
    // The keyboard would cover the answer that appears below.
    FocusScope.of(context).unfocus();
    final memory = ref.read(engineControllerProvider).memory;
    final schema = _known(memory) ?? _newSchema(memory);
    setState(() {
      _busy = true;
      _note = null;
      _preview = null;
    });
    try {
      final reply = await ref.read(engineProvider).memory({
        'do': 'preview',
        'schema': schema.toJson(),
        'question': _question.text.trim(),
        'table': _csv,
      });
      if (!mounted) return;
      setState(() {
        if (reply['blocked'] == true || reply['confirm'] is! String) {
          _note = l.memoryUnread;
        } else {
          _schema = schema;
          _preview = reply;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _note = memoryErrorText(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _learn() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(engineControllerProvider.notifier).changeMemory({
        'do': 'learn',
        'schema': _schema!.toJson(),
        'question': _question.text.trim(),
        'table': _csv,
        'confirm': _preview!['confirm'],
      });
      messenger.showSnackBar(SnackBar(content: Text(l.memorySaved)));
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = memoryErrorText(l, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final memory = ref.watch(engineControllerProvider.select((s) => s.memory));
    final known = _known(memory);
    final language = Localizations.localeOf(context).languageCode;
    final askNames = _tableReady && known == null;
    final ready =
        !_busy &&
        _tableReady &&
        _question.text.trim().isNotEmpty &&
        (known != null || (_en.complete && _ru.complete));
    final preview = _preview;

    return Scaffold(
      appBar: AppBar(title: Text(l.memoryTeach)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          TextField(
            key: const Key('lesson-question'),
            controller: _question,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: l.memoryLessonQuestion,
              helperText: l.memoryLessonQuestionHint,
              helperMaxLines: 3,
            ),
            onChanged: (_) => _edited(),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('lesson-table'),
            controller: _table,
            minLines: 4,
            maxLines: 10,
            style: AppTheme.mono(context, size: 13),
            decoration: InputDecoration(
              labelText: l.memoryLessonTable,
              hintText: 'id,rows,seats\nNorth,24,22\nHill,30,19',
              helperText: l.memoryLessonTableHint,
              helperMaxLines: 4,
              errorText: _table.text.trim().isEmpty || _tableReady
                  ? null
                  : l.memoryLessonTableHint,
              errorMaxLines: 4,
            ),
            onChanged: (_) => _edited(),
          ),
          if (askNames) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.memoryNames,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: l.memorySwap,
                  icon: const Icon(Icons.swap_vert),
                  onPressed: () {
                    _swapped = !_swapped;
                    _edited();
                  },
                ),
              ],
            ),
            Text(l.memoryNamesHint, style: theme.textTheme.bodySmall),
            for (final (title, names, hints) in [
              ('English', _en, ['hall', 'rows', 'seats in one row', 'seats']),
              ('Русский', _ru, ['зал', 'ряды', 'места в одном ряду', 'места']),
            ]) ...[
              const SizedBox(height: 12),
              Text(title, style: theme.textTheme.labelLarge),
              for (final (i, label) in [
                l.memoryNameEntity,
                l.memoryNameColumn(_columns[0]),
                l.memoryNameColumn(_columns[1]),
                l.memoryNameMul(_columns[0], _columns[1]),
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: TextField(
                    key: Key('lesson-$title-$i'),
                    controller: names.all[i],
                    maxLength: 60,
                    decoration: InputDecoration(
                      labelText: label,
                      hintText: hints[i],
                      counterText: '',
                    ),
                    onChanged: (_) => _edited(),
                  ),
                ),
            ],
          ],
          const SizedBox(height: 20),
          if (preview == null)
            FilledButton(
              key: const Key('lesson-check'),
              onPressed: ready ? _check : null,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l.memoryCheck),
            )
          else
            _PreviewCard(
              preview: preview,
              labels: _schema!.labels(language),
              busy: _busy,
              onYes: _learn,
              onNo: () => setState(() {
                _preview = null;
                _note = l.memoryReword;
              }),
            ),
          if (_note != null) ...[
            const SizedBox(height: 12),
            Text(
              _note!,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.preview,
    required this.labels,
    required this.busy,
    required this.onYes,
    required this.onNo,
  });

  final Map<String, dynamic> preview;
  final MemoryLabels labels;
  final bool busy;
  final VoidCallback onYes, onNo;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // "argmax:mul:North", what the lesson has to repeat.
    final confirm = (preview['confirm'] as String).split(':');
    final words = preview['new_words'] as List? ?? const [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              methodName(l, confirm[0], confirm[1], labels),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            SelectableText(
              '${preview['answer']}',
              style: theme.textTheme.headlineSmall,
            ),
            if (words.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                l.memoryNewWords(words.join(', ')),
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            Text(l.memoryIsRight),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  key: const Key('lesson-yes'),
                  onPressed: busy ? null : onYes,
                  child: Text(l.memoryYes),
                ),
                TextButton(
                  onPressed: busy ? null : onNo,
                  child: Text(l.memoryNo),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
