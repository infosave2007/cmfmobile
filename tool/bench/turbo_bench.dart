// Speed, memory and recall of a chat model measured inside the app.
//
// The whole app runs on screen, and the bench goes through its own pieces:
// the engine flags and threads of Settings, EngineController, the engine's
// worker isolate and the foreground service a reply holds. It reads
// `bench/config.json` and `bench/prompts.json` from the app's documents
// folder and appends one JSON line per reply to `bench/results.jsonl`, so a
// new plan needs no rebuild:
//
//   flutter build apk --profile -t tool/bench/turbo_bench.dart
//   adb install -r build/app/outputs/flutter-apk/app-profile.apk
//
// On an iPhone the files go through `devicectl device copy`, and the app must
// stay in front: iOS stops the work of one that does not.
//
// config.json: {"tag": "turbo", "model": "x.cmf", "flags": "CMF_O1_HOST=0",
//               "gpu": false, "npu": false, "threads": 0, "pause": 10,
//               "runs": [{"prompt": "b512_1", "max": 128, "noThink": true}]}
// With "serve": true the app's server is started instead of the runs and left
// on (`adb forward tcp:8080 tcp:8080`), for a client's tests over its API.
// "chat": [{"ask": "...", "new": true, "noThink": false}] sends questions
// through the app's own chat and leaves them on the screen.
// "download": {"repo": "...", "path": "x.cmf"} fetches a ready file with the
// app's own downloader, beside whatever else the plan does.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';

import 'package:cmf_mobile/app.dart';
import 'package:cmf_mobile/core/providers.dart';
import 'package:cmf_mobile/core/util/foreground_task.dart';
import 'package:cmf_mobile/core/util/keep_awake.dart';
import 'package:cmf_mobile/data/models/chat.dart';
import 'package:cmf_mobile/data/models/conversion.dart';
import 'package:cmf_mobile/data/services/inference/inference_engine.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  runApp(
    UncontrolledProviderScope(container: container, child: const CmfApp()),
  );
  await Future<void>.delayed(const Duration(seconds: 3));
  final docs = await getApplicationDocumentsDirectory();
  final out = File('${docs.path}/bench/results.jsonl');
  void write(Map<String, Object?> row) {
    out.writeAsStringSync(
      '${jsonEncode(row)}\n',
      mode: FileMode.append,
      flush: true,
    );
    debugPrint('BENCH ${jsonEncode(row)}');
  }

  final config = File('${docs.path}/bench/config.json');
  if (!config.existsSync()) return;
  final plan = jsonDecode(config.readAsStringSync()) as Map<String, dynamic>;
  // One plan, one launch: a relaunch must not start it again by itself.
  config.renameSync('${docs.path}/bench/config.done.json');
  try {
    await _run(container, plan, '${docs.path}/bench/prompts.json', write);
  } catch (e) {
    write({'tag': plan['tag'], 'error': '$e'});
  }
  write({'tag': plan['tag'], 'end': true});
}

Future<void> _run(
  ProviderContainer container,
  Map<String, dynamic> plan,
  String promptsPath,
  void Function(Map<String, Object?>) write,
) async {
  final prompts =
      jsonDecode(File(promptsPath).readAsStringSync()) as Map<String, dynamic>;
  final settings = container.read(settingsProvider.notifier);
  final before = await container.read(settingsProvider.future);
  await settings.updateSettings(
    (s) => s.copyWith(
      engineFlags: plan['flags'] as String? ?? '',
      useGpu: plan['gpu'] as bool? ?? false,
      useNpu: plan['npu'] as bool? ?? false,
      threads: plan['threads'] as int? ?? 0,
    ),
  );
  await KeepAwake.acquire(KeepAwake.conversion);
  if (plan['download'] case final Map<String, dynamic> d) {
    final path = d['path'] as String;
    final converter = container.read(converterProvider);
    final job = await converter.start(
      repo: d['repo'] as String,
      quant: QuantType.q8Row,
      name: path.split('/').last.replaceAll('.cmf', ''),
      cmfPath: path,
      threads: 4,
    );
    final clock = Stopwatch()..start();
    Timer.periodic(const Duration(seconds: 20), (timer) {
      write({
        'tag': plan['tag'],
        'download': path,
        'state': job.state.name,
        'progress': job.progress,
        's': clock.elapsed.inSeconds,
        'log': job.log.lastOrNull,
      });
      if (job.state != JobState.running) {
        timer.cancel();
      }
    });
    if (plan['model'] == null) {
      while (job.state == JobState.running) {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      write({
        'tag': plan['tag'],
        'download': path,
        'state': job.state.name,
        's': clock.elapsed.inSeconds,
        'log': job.log.reversed.take(6).toList(),
      });
      return;
    }
  }
  final controller = container.read(engineControllerProvider.notifier);
  try {
    final models = await container.read(modelsProvider.future);
    final model = models.firstWhere(
      (m) => m.filePath.endsWith('/${plan['model']}'),
    );
    final pause = Duration(seconds: plan['pause'] as int? ?? 0);
    final loadAt = Stopwatch()..start();
    if (!await controller.loadModel(model)) {
      throw StateError(
        'load: ${container.read(engineControllerProvider).error}',
      );
    }
    write({
      'tag': plan['tag'],
      'model': plan['model'],
      'engine': container.read(engineProvider).name,
      'loadMs': loadAt.elapsedMilliseconds,
      ..._memory(),
    });
    if (plan['serve'] == true) {
      await container.read(serverControllerProvider.notifier).start();
      write({'tag': plan['tag'], 'serving': true});
      await Completer<void>().future;
    }
    // Questions typed into the app's own chat, as a person would see them.
    final chat = container.read(chatControllerProvider.notifier);
    for (final turn
        in (plan['chat'] as List? ?? []).cast<Map<String, dynamic>>()) {
      if (turn['new'] != false) chat.newSession();
      await settings.updateSettings(
        (s) => s.copyWith(disableThinking: turn['noThink'] as bool? ?? false),
      );
      await Future<void>.delayed(const Duration(seconds: 2));
      write({'tag': plan['tag'], 'asking': turn['ask']});
      await chat.send(turn['ask'] as String, []);
      final reply = container
          .read(chatControllerProvider)
          .current!
          .messages
          .last;
      write({
        'tag': plan['tag'],
        'model': plan['model'],
        'ask': turn['ask'],
        'text': reply.content,
        'error': ?reply.error,
        'tokens': reply.stats?.completionTokens,
        'decode': reply.stats?.decodeTokensPerSecond,
        'firstMs': reply.stats?.firstTokenMs,
        ..._memory(),
      });
      await Future<void>.delayed(const Duration(seconds: 4));
    }
    for (final run
        in (plan['runs'] as List? ?? []).cast<Map<String, dynamic>>()) {
      await Future<void>.delayed(pause);
      final p = prompts[run['prompt']] as Map<String, dynamic>;
      _resetPeak();
      final clock = Stopwatch();
      final stamps = <int>[];
      final text = StringBuffer();
      GenerationStats? stats;
      var resident = 0;
      final watch = Platform.isIOS
          ? Timer.periodic(
              const Duration(milliseconds: 100),
              (_) => resident = max(resident, _apple().resident),
            )
          : null;
      await ForegroundTask.acquire(ForegroundTask.generation);
      try {
        clock.start();
        await for (final event
            in container
                .read(engineProvider)
                .generate(
                  GenerationRequest(
                    messages: [
                      if (p['system'] != '')
                        ChatMessage(
                          role: ChatRole.system,
                          content: p['system'] as String,
                        ),
                      ChatMessage(
                        role: ChatRole.user,
                        content: p['user'] as String,
                      ),
                    ],
                    temperature: (run['temperature'] as num? ?? 0).toDouble(),
                    topP: 0.95,
                    maxTokens: run['max'] as int? ?? 128,
                    disableThinking: run['noThink'] as bool? ?? false,
                  ),
                )) {
          if (event.done) {
            stats = event.stats;
          } else {
            stamps.add(clock.elapsedMicroseconds);
            text.write(event.delta);
          }
        }
      } finally {
        watch?.cancel();
        await ForegroundTask.release(ForegroundTask.generation);
      }
      final n = stats?.completionTokens ?? stamps.length;
      write({
        'tag': plan['tag'],
        'model': plan['model'],
        'prompt': run['prompt'],
        'promptTokens': p['tokens'],
        'tokens': n,
        'firstMs': stamps.isEmpty ? null : stamps.first / 1000,
        'decode': stamps.length < 2
            ? null
            : (stamps.length - 1) * 1e6 / (stamps.last - stamps.first),
        'shown': stats?.tokensPerSecond,
        if (p['answer'] != null)
          'found': text.toString().contains(p['answer'] as String),
        'text': text.toString(),
        ..._memory(),
        if (watch != null) 'peakMb': max(resident, _apple().resident) >> 20,
      });
    }
    await controller.unload();
  } finally {
    await settings.updateSettings((_) => before);
    await KeepAwake.release(KeepAwake.conversion);
  }
}

/// What iOS counts of the app: pages in memory, weights included, and the
/// footprint its limit is about, which leaves mapped files out (both bytes).
({int resident, int footprint}) _apple() {
  final lib = ffi.DynamicLibrary.process();
  final task = lib.lookup<ffi.Uint32>('mach_task_self_').value;
  final info = lib
      .lookupFunction<
        ffi.Int32 Function(
          ffi.Uint32,
          ffi.Uint32,
          ffi.Pointer<ffi.Uint32>,
          ffi.Pointer<ffi.Uint32>,
        ),
        int Function(int, int, ffi.Pointer<ffi.Uint32>, ffi.Pointer<ffi.Uint32>)
      >('task_info');
  final out = calloc<ffi.Uint32>(128);
  final count = calloc<ffi.Uint32>()..value = 128;
  try {
    // TASK_VM_INFO: resident_size at byte 16, phys_footprint at byte 144.
    if (info(task, 22, out, count) != 0) return (resident: 0, footprint: 0);
    int u64(int at) => out[at ~/ 4] | out[at ~/ 4 + 1] << 32;
    return (resident: u64(16), footprint: u64(144));
  } finally {
    calloc.free(out);
    calloc.free(count);
  }
}

/// Peak and current resident memory of the app, in MiB.
Map<String, Object?> _memory() {
  if (Platform.isIOS) {
    final m = _apple();
    return {'rssMb': m.resident >> 20, 'anonMb': m.footprint >> 20};
  }
  final status = File('/proc/self/status');
  if (!status.existsSync()) return const {};
  int? read(String key) {
    final line = status
        .readAsLinesSync()
        .where((l) => l.startsWith('$key:'))
        .firstOrNull;
    final kb = line == null
        ? null
        : int.tryParse(RegExp(r'\d+').firstMatch(line)?.group(0) ?? '');
    return kb == null ? null : kb ~/ 1024;
  }

  return {
    'peakMb': read('VmHWM'),
    'rssMb': read('VmRSS'),
    'anonMb': read('RssAnon'),
    'swapMb': read('VmSwap'),
  };
}

/// Starts the peak again from what is resident now.
void _resetPeak() {
  try {
    File('/proc/self/clear_refs').writeAsStringSync('5');
  } catch (_) {
    // Not Linux, or closed to the app: the peak then covers the process.
  }
}
