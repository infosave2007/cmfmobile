import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../l10n/app_localizations.dart';

/// Asks before a download or an import takes the place of a model that keeps
/// a memory: the new file comes without what the user taught the old one.
/// [file] is the name (or the path) of the incoming file. True goes on.
Future<bool> confirmReplace(
  BuildContext context,
  WidgetRef ref,
  String file,
) async {
  final id = file
      .split(RegExp(r'[/\\\\]'))
      .last
      .replaceAll(RegExp(r'\.cmf$', caseSensitive: false), '');
  final models = ref.read(modelsProvider).value ?? const [];
  final remembers = models.any(
    (m) => m.id == id && (m.meta?.hasMemory ?? false),
  );
  if (!remembers) return true;
  final l = AppLocalizations.of(context);
  final go = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l.memoryReplaceTitle),
      content: Text(l.memoryReplaceBody(id)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l.memoryReplace),
        ),
      ],
    ),
  );
  return go == true;
}
