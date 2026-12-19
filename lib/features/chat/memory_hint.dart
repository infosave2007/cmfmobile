import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/models/chat.dart';
import '../../data/models/model_memory.dart';
import '../../l10n/app_localizations.dart';
import 'lesson_screen.dart';
import 'memory_screen.dart';

/// Under a reply to a table: how the question was read, and after a refusal
/// or a table the model was never taught, what can be done about it.
class MemoryHint extends ConsumerWidget {
  const MemoryHint({
    super.key,
    required this.reply,
    required this.question,
    required this.isLast,
  });

  final ChatMessage reply;

  /// The user turn it answers.
  final ChatMessage question;

  /// Only the last reply offers actions: they continue the conversation.
  final bool isLast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = reply.stats;
    final memory = ref.watch(engineControllerProvider.select((s) => s.memory));
    if (stats == null || memory == null || !memory.tables) {
      return const SizedBox.shrink();
    }
    final asked = TableQuestion.of(withAttachments(question));
    if (asked == null) return const SizedBox.shrink();

    final l = AppLocalizations.of(context);
    final schema = memory.schemaFor(asked.columns);
    final answer = MemoryReply.of(stats.route);
    final String? text;
    final buttons = <Widget>[];

    Future<void> teach() async {
      final learned = await Navigator.push(
        context,
        MaterialPageRoute<bool>(
          builder: (_) =>
              LessonScreen(question: asked.question, table: asked.table),
        ),
      );
      // The question that could not be answered now can be.
      if (learned == true) {
        await ref.read(chatControllerProvider.notifier).regenerate();
      }
    }

    if (answer == null) {
      if (schema != null || !isTeachableTable(asked.table)) {
        return const SizedBox.shrink();
      }
      text = l.memoryUnknownTable;
      buttons.add(
        ActionChip(
          avatar: const Icon(Icons.school_outlined, size: 16),
          label: Text(l.memoryTeachThis),
          onPressed: teach,
        ),
      );
    } else if (answer.isRefusal) {
      text = answer.columns.isNotEmpty ? l.memoryPickColumn : null;
      for (final column in answer.columns) {
        buttons.add(
          ActionChip(
            label: Text(column),
            onPressed: () => ref
                .read(chatControllerProvider.notifier)
                .send(
                  '${askAboutColumn(asked.question, column)}\n\n${asked.table}',
                  const [],
                ),
          ),
        );
      }
      if (answer.canTeach) {
        buttons.add(
          ActionChip(
            avatar: const Icon(Icons.school_outlined, size: 16),
            label: Text(l.memoryTeachThis),
            onPressed: teach,
          ),
        );
      }
    } else {
      final reading = answer.reading;
      if (reading == null) return const SizedBox.shrink();
      text = methodName(
        l,
        reading.op,
        reading.role,
        schema?.labels(Localizations.localeOf(context).languageCode),
      );
    }

    final actions = isLast ? buttons : const <Widget>[];
    // A question to pick from says nothing once there is nothing to pick.
    if (actions.isEmpty && (text == null || answer?.isRefusal == true)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (text != null)
            Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          if (actions.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 0, children: actions),
        ],
      ),
    );
  }
}
