// Optional real phone-runtime binding test (macOS host, no emulator):
// CORTIQ_FFI_LIB=/abs/path/libcortiq_ffi.dylib ONE_CMF=/abs/path/model.cmf \
//   flutter test --no-pub tool/one_native_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:cmf_mobile/data/models/chat.dart';
import 'package:cmf_mobile/data/models/local_model.dart';
import 'package:cmf_mobile/data/services/cmf_format.dart';
import 'package:cmf_mobile/data/services/inference/inference_engine.dart';
import 'package:cmf_mobile/data/services/inference/native_engine.dart';
import 'package:flutter_test/flutter_test.dart';

Future<LocalModel> _model(File file) async {
  final meta = await CmfReader.readMetadata(file.path);
  expect(meta.isEmbryo, isTrue);
  expect(meta.isAddon, isFalse);
  expect(meta.tensorCount, 915);
  final stat = file.statSync();
  return LocalModel(
    id: file.uri.pathSegments.last,
    filePath: file.path,
    meta: meta,
    sizeBytes: stat.size,
    modifiedAt: stat.modified,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'ONE: FFI export survives unload and is readable in a new handle',
    () async {
      final engine = NativeCortiqEngine();
      expect(engine.isAvailable, isTrue);
      final base = await _model(File(Platform.environment['ONE_CMF']!));
      final dir = await Directory.systemTemp.createTemp('one-cmf-test-');
      final copy = File('${dir.path}/child.cmf');
      final next = File('${dir.path}/with-tool.cmf');
      Future<String> ask(String text) async {
        final events = await engine
            .generate(
              GenerationRequest(
                messages: [ChatMessage(role: ChatRole.user, content: text)],
                builtinTools: true,
              ),
            )
            .toList();
        expect(events.last.stats?.completionTokens, 0);
        return events.map((e) => e.delta).join();
      }

      try {
        await engine.loadModel(base);
        final before = engine.oneInfo!;
        const edit = {
          'keys': ['ONE mobile test memo'],
          'text': 'A seven-sided figure.',
        };
        final saved = engine.exportOne(base, copy.path, edit);
        // unload must wait for the queued export, even if requested immediately.
        await Future.wait([saved, engine.unload()]);
        expect(engine.oneInfo, isNull);
        await engine.loadModel(await _model(copy));
        expect(engine.oneInfo, (cards: before.cards + 1, tools: before.tools));
        await expectLater(
          engine.exportOne(base, copy.path, edit),
          throwsStateError,
        );
        expect(await ask('ONE mobile test memo?'), edit['text']);
        await engine.exportOne(engine.loadedModel!, next.path, {
          'name': 'library',
          'argument': 'title',
          'description': 'Look up books by title',
        });
        await engine.loadModel(await _model(next));
        expect(engine.oneInfo, (
          cards: before.cards + 1,
          tools: before.tools + 1,
        ));
        expect(await ask('ONE mobile test memo?'), edit['text']);
        expect(jsonDecode(await ask('/library The Castle')), {
          'name': 'library',
          'arguments': {'title': 'The Castle'},
          'executed': false,
        });
        expect(await ask('/one'), contains('library'));
        expect(jsonDecode(await ask('/one test'))['cards'], before.cards + 1);
      } finally {
        await engine.unload();
        if (await copy.exists()) await copy.delete();
        if (await next.exists()) await next.delete();
        await dir.delete();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
