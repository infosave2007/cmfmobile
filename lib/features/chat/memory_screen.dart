import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/companion.dart' show cleanEngineError;
import '../../data/models/model_memory.dart';
import '../../l10n/app_localizations.dart';
import 'lesson_screen.dart';

/// "which has the most · seats": an operation over a column, in words.
String methodName(
  AppLocalizations l,
  String op,
  String role,
  MemoryLabels? labels,
) {
  final operation = switch (op) {
    'sum' => l.memoryOpSum,
    'max' => l.memoryOpMax,
    'min' => l.memoryOpMin,
    'argmax' => l.memoryOpArgmax,
    'argmin' => l.memoryOpArgmin,
    _ => op,
  };
  return labels == null ? operation : '$operation · ${labels.column(role)}';
}

/// What an edit of the memory failed with, in the user's language when the
/// cause is one a person can act on.
String memoryErrorText(AppLocalizations l, Object error) {
  final text = cleanEngineError(error.toString());
  return text.contains('already exists') || text.contains('already used')
      ? l.memoryKnown
      : '${l.memoryFailed}: $text';
}

/// The memory of the loaded model: the tables it was taught and the answers it
/// gives word for word. Every change is written into the model file at once.
class MemoryScreen extends ConsumerWidget {
  const MemoryScreen({super.key});

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> request,
  ) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(engineControllerProvider.notifier).changeMemory(request);
      messenger.showSnackBar(SnackBar(content: Text(l.memorySaved)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(memoryErrorText(l, e))));
    }
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    String name,
    Map<String, dynamic> request,
  ) async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(l.memoryRemoveConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l.actionDelete),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await _change(context, ref, request);
    }
  }

  Future<void> _addCard(BuildContext context, WidgetRef ref) async {
    final request = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _CardDialog(),
    );
    if (request != null && context.mounted) {
      await _change(context, ref, request);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final language = Localizations.localeOf(context).languageCode;
    final memory = ref.watch(engineControllerProvider.select((s) => s.memory));
    final busy = ref.watch(chatControllerProvider.select((s) => s.generating));

    return Scaffold(
      appBar: AppBar(title: Text(l.memoryTitle)),
      body: memory == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                Text(l.memoryNote, style: muted),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (memory.tables)
                      FilledButton.icon(
                        icon: const Icon(Icons.school_outlined, size: 18),
                        label: Text(l.memoryTeach),
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<bool>(
                                  builder: (_) => const LessonScreen(),
                                ),
                              ),
                      ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add_comment_outlined, size: 18),
                      label: Text(l.memoryAddCard),
                      onPressed: busy ? null : () => _addCard(context, ref),
                    ),
                  ],
                ),
                if (memory.topics.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(l.memoryTables, style: theme.textTheme.titleMedium),
                  for (final topic in memory.topics)
                    _TopicTile(
                      methods: topic,
                      language: language,
                      onRemove: busy
                          ? null
                          : (m) => _remove(
                              context,
                              ref,
                              methodName(
                                l,
                                m.op,
                                m.role,
                                m.schema.labels(language),
                              ),
                              {
                                'do': 'revoke',
                                'project': m.schema.project,
                                'topic': m.schema.topic,
                                'op': m.op,
                                'column': m.role,
                              },
                            ),
                    ),
                ],
                if (memory.cards.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(l.memoryCards, style: theme.textTheme.titleMedium),
                  // New ones are added at the end; show them first.
                  for (final card in memory.cards.reversed)
                    ExpansionTile(
                      key: PageStorageKey(card.keys.join('\n')),
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 8),
                      shape: const Border(),
                      title: Text(card.keys.join(' / ')),
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: SelectableText(card.text)),
                            IconButton(
                              tooltip: l.actionDelete,
                              icon: const Icon(Icons.delete_outline, size: 20),
                              onPressed: busy
                                  ? null
                                  : () => _remove(
                                      context,
                                      ref,
                                      card.keys.first,
                                      {'do': 'forget', 'key': card.keys.first},
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ),
                ],
              ],
            ),
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({
    required this.methods,
    required this.language,
    required this.onRemove,
  });

  final List<MemoryMethod> methods;
  final String language;
  final ValueChanged<MemoryMethod>? onRemove;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final schema = methods.first.schema;
    final labels = schema.labels(language);
    return ExpansionTile(
      key: PageStorageKey('${schema.project}/${schema.topic}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      shape: const Border(),
      title: Text(labels.entity),
      subtitle: Text(
        'id, ${schema.a}, ${schema.b}',
        style: AppTheme.mono(
          context,
          size: 11,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        for (final m in methods)
          Row(
            children: [
              Expanded(child: Text(methodName(l, m.op, m.role, labels))),
              IconButton(
                tooltip: l.actionDelete,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18),
                onPressed: onRemove == null ? null : () => onRemove!(m),
              ),
            ],
          ),
      ],
    );
  }
}

class _CardDialog extends StatefulWidget {
  const _CardDialog();

  @override
  State<_CardDialog> createState() => _CardDialogState();
}

class _CardDialogState extends State<_CardDialog> {
  final _question = TextEditingController();
  final _answer = TextEditingController();

  @override
  void dispose() {
    _question.dispose();
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.memoryAddCard),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l.memoryCardHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _question,
              autofocus: true,
              maxLength: 128,
              decoration: InputDecoration(labelText: l.memoryCardQuestion),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _answer,
              maxLength: 2000,
              minLines: 2,
              maxLines: 6,
              decoration: InputDecoration(labelText: l.memoryCardAnswer),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.actionCancel),
        ),
        FilledButton(
          onPressed:
              _question.text.trim().isEmpty || _answer.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, <String, dynamic>{
                  'do': 'remember',
                  'keys': [_question.text.trim()],
                  'answer': _answer.text.trim(),
                }),
          child: Text(l.actionSave),
        ),
      ],
    );
  }
}
