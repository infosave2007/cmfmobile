import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/util/formats.dart';
import '../../data/models/local_model.dart';
import '../../data/services/inference/inference_engine.dart';
import '../../l10n/app_localizations.dart';

/// Only the model picker can request a write. The UI chooses the destination,
/// never the input text, model, system prompt, or HTTP client.
class OneCopyTile extends ConsumerWidget {
  const OneCopyTile({super.key, required this.model});

  final LocalModel model;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Object engine = ref.watch(engineProvider);
    if (engine is! OneExporter) return const SizedBox.shrink();
    final info = engine.oneInfo;
    if (info == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    return ListTile(
      leading: const Icon(Icons.library_add_outlined),
      title: Text(l.oneCopy),
      isThreeLine: true,
      subtitle: Text(
        '${l.oneCard}: ${info.cards} · ${l.oneTool}: ${info.tools}\n'
        '/one · /one test',
      ),
      onTap: () {
        final repo = ref.read(modelRepositoryProvider);
        final library = ref.read(modelsProvider.notifier);
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => OneCopyDialog(
            source: model,
            save: (draft) async {
              final dir = await repo.modelsDir();
              final id =
                  'one-personal-${DateTime.now().microsecondsSinceEpoch}';
              await engine.exportOne(model, '${dir.path}/$id.cmf', draft);
              await library.refresh();
              return id;
            },
          ),
        );
      },
    );
  }
}

class OneCopyDialog extends StatefulWidget {
  const OneCopyDialog({super.key, required this.source, required this.save});

  final LocalModel source;
  final Future<String> Function(Map<String, Object>) save;

  @override
  State<OneCopyDialog> createState() => _OneCopyDialogState();
}

class _OneCopyDialogState extends State<OneCopyDialog> {
  final _key = TextEditingController();
  final _argument = TextEditingController();
  final _text = TextEditingController();
  bool _tool = false, _confirm = false, _busy = false, _failed = false;
  String? _saved;

  @override
  void dispose() {
    _key.dispose();
    _argument.dispose();
    _text.dispose();
    super.dispose();
  }

  void _changed(String _) => setState(() => _confirm = false);

  bool get _valid {
    if (_key.text.trim().isEmpty || _text.text.trim().isEmpty) return false;
    final id = RegExp(r'^[a-zA-Z0-9_]{1,64}$');
    return _tool
        ? id.hasMatch(_key.text.trim()) && id.hasMatch(_argument.text.trim())
        : !_key.text.trim().startsWith('/');
  }

  Future<void> _save() async {
    if (!_valid || !_confirm || _busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      _saved = await widget.save(
        _tool
            ? {
                'name': _key.text.trim(),
                'argument': _argument.text.trim(),
                'description': _text.text.trim(),
              }
            : {
                'keys': [_key.text.trim()],
                'text': _text.text.trim(),
              },
      );
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final done = _saved != null;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(l.oneCopy),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (done) ...[
                Text('$_saved.cmf'),
                const SizedBox(height: 12),
                Text(l.oneReady),
              ] else if (_busy)
                const LinearProgressIndicator()
              else ...[
                Text(
                  '${widget.source.id} · ~${formatBytes(widget.source.sizeBytes)}',
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(l.oneCard)),
                    ButtonSegment(value: true, label: Text(l.oneTool)),
                  ],
                  selected: {_tool},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setState(() {
                    _tool = v.single;
                    _key.clear();
                    _argument.clear();
                    _text.clear();
                    _confirm = _failed = false;
                  }),
                ),
                TextField(
                  controller: _key,
                  autocorrect: false,
                  onChanged: _changed,
                  decoration: InputDecoration(
                    labelText: _tool ? l.oneToolName : l.oneQuestion,
                  ),
                ),
                if (_tool)
                  TextField(
                    controller: _argument,
                    autocorrect: false,
                    onChanged: _changed,
                    decoration: InputDecoration(
                      labelText: l.oneArgument,
                      hintText: 'city',
                    ),
                  ),
                TextField(
                  controller: _text,
                  minLines: 2,
                  maxLines: 5,
                  onChanged: _changed,
                  decoration: InputDecoration(
                    labelText: _tool ? l.oneDescription : l.oneAnswer,
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _confirm,
                  onChanged: _valid
                      ? (v) => setState(() => _confirm = v ?? false)
                      : null,
                  title: Text(
                    l.oneConsent,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (_failed)
                  Text(
                    l.oneError,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(done ? l.actionClose : l.actionCancel),
          ),
          if (!done)
            FilledButton(
              onPressed: !_busy && _valid && _confirm ? _save : null,
              child: Text(l.actionSave),
            ),
        ],
      ),
    );
  }
}
