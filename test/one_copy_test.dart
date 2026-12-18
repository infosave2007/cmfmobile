import 'dart:io';

import 'package:cmf_mobile/core/providers.dart';
import 'package:cmf_mobile/data/models/local_model.dart';
import 'package:cmf_mobile/data/services/inference/demo_engine.dart';
import 'package:cmf_mobile/data/services/inference/inference_engine.dart';
import 'package:cmf_mobile/data/services/model_repository.dart';
import 'package:cmf_mobile/features/chat/one_copy_dialog.dart';
import 'package:cmf_mobile/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _source = LocalModel(
  id: 'one',
  filePath: '/private/models/one.cmf',
  sizeBytes: 680000000,
  modifiedAt: DateTime(2026),
);

class _Library extends ModelRepository {
  int reads = 0;

  @override
  Future<Directory> modelsDir() async => Directory('/private/models');

  @override
  Future<List<LocalModel>> list() async {
    reads++;
    return [_source];
  }
}

class _Engine extends DemoEngine implements OneExporter {
  @override
  ({int cards, int tools})? oneInfo = (cards: 1, tools: 2);

  final writes = <Map<String, Object>>[];
  bool fail = false;

  @override
  Future<void> exportOne(
    LocalModel source,
    String destination,
    Map<String, Object> draft,
  ) async {
    expect(source, same(_source));
    expect(
      destination,
      matches(RegExp(r'^/private/models/one-personal-[0-9]+\.cmf$')),
    );
    writes.add(draft);
    if (fail) throw StateError('private error');
  }
}

Future<_Library> _open(WidgetTester tester, InferenceEngine engine) async {
  final library = _Library();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        engineProvider.overrideWithValue(engine),
        modelRepositoryProvider.overrideWithValue(library),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: OneCopyTile(model: _source)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return library;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ordinary models and old engines expose no write action', (
    tester,
  ) async {
    await _open(tester, DemoEngine());
    expect(find.byType(ListTile), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, _Engine()..oneInfo = null);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets(
    'save requires explicit consent after editing; no path from text',
    (tester) async {
      final engine = _Engine();
      final library = await _open(tester, engine);
      expect(find.textContaining('/one test'), findsOneWidget);
      await _tap(tester, find.byType(ListTile));
      await tester.enterText(find.byType(TextField).first, '  ../question  ');
      await tester.enterText(find.byType(TextField).last, 'answer');
      await tester.pumpAndSettle();
      final save = find.byType(FilledButton);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await _tap(tester, find.byType(Checkbox));
      await tester.enterText(find.byType(TextField).last, 'answer 2');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      expect(engine.writes, isEmpty);
      await _tap(tester, find.byType(Checkbox));
      final reads = library.reads;
      await _tap(tester, save);
      expect(engine.writes.single, {
        'keys': ['../question'],
        'text': 'answer 2',
      });
      expect(library.reads, greaterThan(reads));
      expect(find.textContaining('Select the new copy'), findsOneWidget);
      expect(engine.loadedModel, isNull);
    },
  );

  testWidgets('tool is data only and failure does not claim success', (
    tester,
  ) async {
    final engine = _Engine()..fail = true;
    await _open(tester, engine);
    await _tap(tester, find.byType(ListTile));
    await _tap(tester, find.text('Tool'));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'forecast');
    await tester.enterText(fields.at(1), 'city');
    await tester.enterText(fields.at(2), 'Forecast for a city');
    await tester.pumpAndSettle();
    await _tap(tester, find.byType(Checkbox));
    await _tap(tester, find.byType(FilledButton));
    expect(engine.writes.single, {
      'name': 'forecast',
      'argument': 'city',
      'description': 'Forecast for a city',
    });
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(find.textContaining('private error'), findsNothing);
    await _tap(tester, find.text('Cancel'));
    expect(engine.writes, hasLength(1));
  });
}
