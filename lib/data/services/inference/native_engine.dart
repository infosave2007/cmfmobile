import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import '../../../core/util/performance_hint.dart';
import '../../models/chat.dart';
import '../../models/local_model.dart';
import '../cmf_format.dart';
import 'demo_engine.dart' show DemoEngine;
import 'engine_tuning.dart';
import 'inference_engine.dart';

// C ABI of cortiq-ffi >= 0.3.10 (cmf crates/cortiq-ffi, native/cortiq_ffi.h):
//   const char* cortiq_version(void);
//   const char* cortiq_last_error(void);           — thread-local
//   void*       cortiq_load(const char* path);     — mmap, NULL on error
//   void        cortiq_free(void* handle);
//   int32_t     cortiq_chat(h, prompt, max_tokens, cb, user);
//   int32_t     cortiq_chat_messages(h, messages_json, max_tokens, cb, user);
//   int32_t     cortiq_complete(h, prompt, max_tokens, cb, user);
//   int32_t     cortiq_set_options(h, options_json);  — partial JSON,
//               keys: temperature top_p top_k repetition_penalty min_p
//               seed greedy enable_thinking builtin_tools; sticky per handle
//   const char* cortiq_last_route(h);  — who answered, JSON
//   const char* cortiq_last_tools(h);  — what calc and table did, JSON
//   const char* cortiq_memory(h, request_json);  — the file's own cards and
//               tables (Embryo alpha); NULL on error, or without a memory
// Callbacks fire synchronously on the calling thread and the call blocks,
// so generation runs in a worker isolate; cancellation is a shared byte in
// native memory that the callback checks (returning false stops decoding).
// The worker outlives a single generation: its thread is the one the engine
// pins to the big cores, so keeping it saves both the isolate spin-up and
// the re-pin on every reply.
typedef _VersionNative = ffi.Pointer<Utf8> Function();
typedef _LastErrorNative = ffi.Pointer<Utf8> Function();
typedef _LoadNative = ffi.Pointer<ffi.Void> Function(ffi.Pointer<Utf8>);
typedef _LoadDart = ffi.Pointer<ffi.Void> Function(ffi.Pointer<Utf8>);
typedef _FreeNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _FreeDart = void Function(ffi.Pointer<ffi.Void>);
typedef _TokenCbNative =
    ffi.Bool Function(ffi.Pointer<Utf8>, ffi.Pointer<ffi.Void>);
typedef _GenNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Void>,
      ffi.Pointer<Utf8>,
      ffi.Uint32,
      ffi.Pointer<ffi.NativeFunction<_TokenCbNative>>,
      ffi.Pointer<ffi.Void>,
    );
typedef _GenDart =
    int Function(
      ffi.Pointer<ffi.Void>,
      ffi.Pointer<Utf8>,
      int,
      ffi.Pointer<ffi.NativeFunction<_TokenCbNative>>,
      ffi.Pointer<ffi.Void>,
    );
typedef _SetOptionsNative =
    ffi.Int32 Function(ffi.Pointer<ffi.Void>, ffi.Pointer<Utf8>);
typedef _SetOptionsDart =
    int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<Utf8>);
typedef _SetGpuNative = ffi.Void Function(ffi.Bool);
typedef _SetGpuDart = void Function(bool);
typedef _GpuAvailableNative = ffi.Bool Function();
typedef _GpuAvailableDart = bool Function();
typedef _NpuSetDirNative = ffi.Void Function(ffi.Pointer<Utf8>);
typedef _NpuSetDirDart = void Function(ffi.Pointer<Utf8>);
typedef _NpuStatusNative = ffi.Pointer<Utf8> Function();
typedef _NpuStatusDart = ffi.Pointer<Utf8> Function();
typedef _SetThreadsNative = ffi.Void Function(ffi.Int32);
typedef _SetThreadsDart = void Function(int);
typedef _WorkerTidsNative =
    ffi.Int32 Function(ffi.Pointer<ffi.Int32>, ffi.Int32);
typedef _WorkerTidsDart = int Function(ffi.Pointer<ffi.Int32>, int);
typedef _CancelNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _CancelDart = void Function(ffi.Pointer<ffi.Void>);
typedef _ExecInfoNative = ffi.Pointer<Utf8> Function();
typedef _WorkerStartNative = ffi.Int32 Function(ffi.Pointer<Utf8>);
typedef _WorkerStartDart = int Function(ffi.Pointer<Utf8>);
typedef _SetPeerNative = ffi.Int32 Function(ffi.Pointer<Utf8>);
typedef _SetPeerDart = int Function(ffi.Pointer<Utf8>);
typedef _PeerStatsNative = ffi.Pointer<Utf8> Function();
typedef _LastRouteNative = ffi.Pointer<Utf8> Function(ffi.Pointer<ffi.Void>);
typedef _MemoryNative =
    ffi.Pointer<Utf8> Function(ffi.Pointer<ffi.Void>, ffi.Pointer<Utf8>);
typedef _SttTranscribeNative =
    ffi.Pointer<Utf8> Function(
      ffi.Pointer<ffi.Void>,
      ffi.Pointer<Utf8>,
      ffi.Pointer<Utf8>,
    );
typedef _SttTranscribeDart =
    ffi.Pointer<Utf8> Function(
      ffi.Pointer<ffi.Void>,
      ffi.Pointer<Utf8>,
      ffi.Pointer<Utf8>,
    );

typedef _DecisionNative =
    ffi.Pointer<Utf8> Function(
      ffi.Pointer<ffi.Void>,
      ffi.Pointer<Utf8>,
      ffi.Pointer<Utf8>,
      ffi.Pointer<Utf8>,
    );
typedef _DecisionDart =
    ffi.Pointer<Utf8> Function(
      ffi.Pointer<ffi.Void>,
      ffi.Pointer<Utf8>,
      ffi.Pointer<Utf8>,
      ffi.Pointer<Utf8>,
    );

ffi.DynamicLibrary _openLibrary() {
  if (Platform.isAndroid) return ffi.DynamicLibrary.open('libcortiq_ffi.so');
  if (Platform.isIOS) return ffi.DynamicLibrary.process();
  final override = Platform.environment['CORTIQ_FFI_LIB'];
  return ffi.DynamicLibrary.open(override ?? 'libcortiq_ffi.dylib');
}

/// FFI binding to the cortiq runtime (CMF inference in Rust).
///
/// Optional: when libcortiq_ffi is not bundled, [isAvailable] is false and
/// the app falls back to [DemoEngine]. Build/bundling: native/README.md.
class NativeCortiqEngine extends InferenceEngine {
  NativeCortiqEngine() {
    try {
      final lib = _openLibrary();
      lib.lookup('cortiq_load'); // probe
      _lib = lib;
      _free = lib.lookupFunction<_FreeNative, _FreeDart>('cortiq_free');
      try {
        lib.lookup('cortiq_decision_load');
        lib.lookup('cortiq_decision_request');
        _decisionFree = lib.lookupFunction<_FreeNative, _FreeDart>(
          'cortiq_decision_free',
        );
      } catch (_) {
        _decisionFree = null;
      }
      try {
        // Mobile runtime >= 0.8.56: the Whisper handle (cortiq_stt_*), a
        // handle type of its own like decisions.
        lib.lookup('cortiq_stt_load');
        lib.lookup('cortiq_stt_transcribe');
        _sttFree = lib.lookupFunction<_FreeNative, _FreeDart>(
          'cortiq_stt_free',
        );
      } catch (_) {
        _sttFree = null;
      }
      _version = lib
          .lookupFunction<_VersionNative, _VersionNative>('cortiq_version')()
          .toDartString();
      try {
        _setOptions = lib.lookupFunction<_SetOptionsNative, _SetOptionsDart>(
          'cortiq_set_options',
        );
        _setGpu = lib.lookupFunction<_SetGpuNative, _SetGpuDart>(
          'cortiq_set_gpu',
        );
      } catch (_) {
        _setOptions = null; // pre-0.3.10 library
        _setGpu = null;
      }
      try {
        // cortiq-ffi >= 0.5.30. cortiq_set_gpu is accepted even by a runtime
        // with no Vulkan/Metal backend linked in, so cortiq_gpu_available is
        // the only way to tell whether the switch does anything;
        // cortiq_set_threads replaces the process-wide CMF_THREADS; the
        // worker tids feed Android's performance hints.
        _gpuAvailable = lib
            .lookupFunction<_GpuAvailableNative, _GpuAvailableDart>(
              'cortiq_gpu_available',
            );
        _setThreads = lib.lookupFunction<_SetThreadsNative, _SetThreadsDart>(
          'cortiq_set_threads',
        );
        _workerTids = lib.lookupFunction<_WorkerTidsNative, _WorkerTidsDart>(
          'cortiq_worker_tids',
        );
      } catch (_) {
        _gpuAvailable = null;
        _setThreads = null;
        _workerTids = null;
      }
      try {
        // Mobile runtime with the NPU lane (Android): the switch, the
        // directory of the Hexagon module and the lane's status.
        _setNpu = lib.lookupFunction<_SetGpuNative, _SetGpuDart>(
          'cortiq_set_npu',
        );
        _npuSetDir = lib.lookupFunction<_NpuSetDirNative, _NpuSetDirDart>(
          'cortiq_npu_set_lib_dir',
        );
        _npuStatus = lib.lookupFunction<_NpuStatusNative, _NpuStatusDart>(
          'cortiq_npu_status',
        );
      } catch (_) {
        _setNpu = null;
        _npuSetDir = null;
        _npuStatus = null;
      }
      try {
        // cortiq-ffi >= 0.5.32. Without it, cancelling can only be noticed
        // between tokens — which never happens during a prefill, so Stop
        // does nothing for the first minute of a long prompt.
        _cancelNative = lib.lookupFunction<_CancelNative, _CancelDart>(
          'cortiq_cancel',
        );
      } catch (_) {
        _cancelNative = null;
      }
      try {
        // cortiq-ffi >= 0.5.33: {"simd":"neon","threads":4,"gpu_backend":true}
        // straight from the runtime. Before it, the app assembled that line
        // itself from a thread count it had read too early — which is how
        // About came to claim one thread while four were running.
        _execInfo = lib.lookupFunction<_ExecInfoNative, _ExecInfoNative>(
          'cortiq_execution_info',
        );
      } catch (_) {
        _execInfo = null;
      }
      try {
        // cortiq-ffi >= 0.5.70 — the network split. Optional like everything
        // above, so a phone still running an older runtime keeps working; it
        // simply has no companion, which [supportsCompanion] reports.
        _workerStart = lib.lookupFunction<_WorkerStartNative, _WorkerStartDart>(
          'cortiq_worker_start',
        );
        _setPeer = lib.lookupFunction<_SetPeerNative, _SetPeerDart>(
          'cortiq_set_peer',
        );
        _peerStats = lib.lookupFunction<_PeerStatsNative, _PeerStatsNative>(
          'cortiq_peer_stats',
        );
      } catch (_) {
        _workerStart = null;
        _setPeer = null;
        _peerStats = null;
      }
    } catch (_) {
      _lib = null;
    }
  }

  ffi.DynamicLibrary? _lib;
  _FreeDart? _free;
  _FreeDart? _decisionFree;
  _FreeDart? _sttFree;
  bool _decision = false;
  bool _speech = false;
  bool _unloading = false;
  @override
  bool get supportsDecisions => _decisionFree != null;
  @override
  bool get isDecisionModel => _decision;
  @override
  bool get supportsTranscription => _sttFree != null;
  @override
  bool get isSpeechModel => _speech;
  _SetOptionsDart? _setOptions;
  _SetGpuDart? _setGpu;
  _GpuAvailableDart? _gpuAvailable;
  _SetGpuDart? _setNpu;
  _NpuSetDirDart? _npuSetDir;
  _NpuStatusDart? _npuStatus;
  _SetThreadsDart? _setThreads;
  _WorkerTidsDart? _workerTids;
  _CancelDart? _cancelNative;
  _ExecInfoNative? _execInfo;
  _WorkerStartDart? _workerStart;
  _SetPeerDart? _setPeer;
  _PeerStatsNative? _peerStats;
  String _version = '';

  ffi.Pointer<ffi.Void> _handle = ffi.nullptr;
  LocalModel? _loaded;

  /// Pool size pushed to the engine for the loaded model (null = engine
  /// default). Surfaced through [name] so About shows what actually runs.
  int? _poolThreads;

  /// The native runtime allows one generate call per handle at a time
  /// (cortiq_ffi.h), and both the chat and the embedded server share this
  /// engine — so generations are serialized through this chain.
  Future<void> _generations = Future.value();

  /// Cancel flag of the generation currently running (1 = stop). Allocated
  /// per generation and freed when its worker isolate reports completion.
  ffi.Pointer<ffi.Uint8>? _activeCancel;

  @override
  bool get isAvailable => _lib != null;

  @override
  void setGpu(bool enable) {
    if (_setGpu != null) {
      _setGpu!(enable);
    }
  }

  @override
  bool? get gpuBackendAvailable => _gpuAvailable?.call();

  @override
  void setNpu(bool enable) => _setNpu?.call(enable);

  @override
  void configureNpu(String libDir) {
    final set = _npuSetDir;
    if (set == null) return;
    final dir = libDir.toNativeUtf8();
    try {
      set(dir);
    } finally {
      malloc.free(dir);
    }
  }

  @override
  NpuStatus? get npuStatus {
    final status = _npuStatus;
    if (status == null) return null;
    try {
      final ptr = status();
      if (ptr == ffi.nullptr) return null;
      final json = jsonDecode(ptr.toDartString()) as Map<String, dynamic>;
      if (json['supported'] != true) return null;
      return NpuStatus.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  @override
  String get name {
    final base = _version.isEmpty ? 'cortiq-native' : 'cortiq-native $_version';
    // Prefer what the runtime says about itself; fall back to the pool size
    // we counted only when it cannot say (pre-0.5.33).
    final info = _executionInfo();
    if (info != null) {
      final parts = <String>[
        // The runtime counts its workers; the calling thread computes too.
        if (info['threads'] case final int n when n > 0)
          '${n > 1 ? n + 1 : n} threads',
        if (info['simd'] case final String s when s.isNotEmpty) s,
        if (info['gpu_backend'] == true) 'gpu',
      ];
      if (parts.isNotEmpty) return '$base · ${parts.join(' · ')}';
      return base;
    }
    final pool = _poolThreads;
    return pool == null
        ? base
        : '$base · ${pool > 1 ? pool + 1 : pool} threads';
  }

  /// The runtime's own account of how it will execute, or null before
  /// 0.5.33. Read on demand: the thread count is only final once a model is
  /// loaded, and the string it returns is borrowed, so it is decoded at once.
  Map<String, dynamic>? _executionInfo() {
    final execInfo = _execInfo;
    if (execInfo == null) return null;
    try {
      final ptr = execInfo();
      if (ptr == ffi.nullptr) return null;
      final decoded = jsonDecode(ptr.toDartString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  @override
  LocalModel? get loadedModel => _loaded;

  @override
  Future<void> loadModel(
    LocalModel model, {
    int threads = 0,
    String engineFlags = '',
  }) async {
    if (!isAvailable) {
      throw StateError('native cortiq runtime is not bundled');
    }
    // Structural pre-flight: a clear Dart error beats a native crash
    // mid-generation (missing attention tensors, mislabeled layers…).
    final problems = await CmfValidator.validate(model.filePath);
    if (problems.isNotEmpty) {
      throw StateError(problems.first);
    }
    await unload();
    // The pool is built inside cortiq_load and lives as long as the handle,
    // so all of this has to be set before the call, not before the
    // generation. From 0.5.30 the thread count has a proper entry point. It
    // counts workers, and the engine's own choice forgets the calling thread
    // (see [EngineTuning]), so on auto the app sizes the pool too wherever it
    // can tell the big cores apart.
    final setThreads = _setThreads;
    if (setThreads != null) {
      final workers = EngineTuning.workersFor(threads);
      setThreads(workers);
      _poolThreads = workers > 0 ? workers : null;
      // threads: null — sized natively above; this also clears a CMF_THREADS
      // an older runtime may have been given.
      EngineTuning.apply(threads: null, flags: engineFlags);
    } else {
      _poolThreads = EngineTuning.apply(threads: threads, flags: engineFlags);
    }
    // mmap + header parse can take a moment on big files — off the UI
    // isolate; the returned pointer is process-wide.
    final meta = await CmfReader.readMetadata(model.filePath);
    final isDecision = meta.isDecision;
    final isSpeech = meta.isSpeechToText;
    if (isDecision && !supportsDecisions) {
      throw UnsupportedError('CMF Decision requires the mobile 0.8.54 runtime');
    }
    if (isSpeech && !supportsTranscription) {
      throw UnsupportedError(
        'speech-to-text requires the mobile 0.8.56 runtime',
      );
    }
    // Three handle types, one per loader; they must never be mixed.
    final loadSymbol = isDecision
        ? 'cortiq_decision_load'
        : isSpeech
        ? 'cortiq_stt_load'
        : 'cortiq_load';
    final address = await Isolate.run(() {
      final lib = _openLibrary();
      final load = lib.lookupFunction<_LoadNative, _LoadDart>(loadSymbol);
      final lastError = lib.lookupFunction<_LastErrorNative, _LastErrorNative>(
        'cortiq_last_error',
      );
      final pathPtr = model.filePath.toNativeUtf8();
      try {
        final handle = load(pathPtr);
        if (handle == ffi.nullptr) {
          throw StateError('$loadSymbol: ${lastError().toDartString()}');
        }
        return handle.address;
      } finally {
        calloc.free(pathPtr);
      }
    });
    _decision = isDecision;
    _speech = isSpeech;
    _handle = ffi.Pointer.fromAddress(address);
    _loaded = model;
    _context =
        isDecision ||
            isSpeech ||
            _lib?.providesSymbol('cortiq_context_length') != true
        ? 0
        : _lib!.lookupFunction<
            ffi.Int32 Function(ffi.Pointer<ffi.Void>),
            int Function(ffi.Pointer<ffi.Void>)
          >('cortiq_context_length')(_handle);
    // The pool exists only once a model is loaded, so this is the first
    // moment its real size is knowable — and on auto it is the only way to
    // know what the engine picked.
    _workerIds = _readWorkerTids();
    if (_workerIds.isNotEmpty) _poolThreads = _workerIds.length;
  }

  /// Kernel thread ids of the engine's worker pool, empty when the runtime
  /// predates 0.5.30 or is not on Android/Linux. Used for the platform
  /// performance hints, which need the threads that actually do the work.
  List<int> get workerThreadIds => _workerIds;
  List<int> _workerIds = const [];

  List<int> _readWorkerTids() {
    final workerTids = _workerTids;
    if (workerTids == null) return const [];
    const cap = 32;
    final buffer = calloc<ffi.Int32>(cap);
    try {
      final total = workerTids(buffer, cap);
      if (total <= 0) return const [];
      return [for (var i = 0; i < (total < cap ? total : cap); i++) buffer[i]];
    } finally {
      calloc.free(buffer);
    }
  }

  // --- network split (cortiq-ffi >= 0.5.70) ---------------------------------

  /// True when the runtime carries the split ABI. Older libraries load and
  /// run exactly as before, they just have no companion to offer.
  @override
  bool get supportsCompanion => _setPeer != null;

  /// Serves this device's copy of [modelPath] to somebody else's coordinator.
  ///
  /// The listener lives on a background thread, but the port is bound and the
  /// file checked on this one, so a busy port or a missing file is an
  /// exception here rather than a thread that quietly died. A token is
  /// mandatory for anything but loopback — the runtime refuses to listen
  /// without one, and it travels in clear text, so this belongs on a cable or
  /// a network you trust (native/README.md).
  @override
  void startWorker({
    required String modelPath,
    required String listen,
    String token = '',
  }) {
    final workerStart = _workerStart;
    if (workerStart == null) {
      throw StateError('this runtime has no worker ABI (needs cortiq 0.5.70)');
    }
    final config = jsonEncode({
      'model': modelPath,
      'listen': listen,
      if (token.isNotEmpty) 'token': token,
    }).toNativeUtf8();
    try {
      if (workerStart(config) != 0) {
        throw StateError('cortiq_worker_start: ${_lastErrorText()}');
      }
    } finally {
      calloc.free(config);
    }
  }

  /// Routes every later generation through [addr], which must hold the same
  /// `.cmf` file — the handshake compares `dir_hash` and refuses a stranger.
  ///
  /// [split] is the first layer the peer runs, so 0 leaves this side holding
  /// only the tokenizer. [head] moves `lm_head` and the sampler across too and
  /// brings back a token id instead of a hidden state; on a phone that was
  /// worth about 29 ms of a 73 ms token, because the head does not shrink as
  /// layers move away. [dtype] `f32` reproduces local text bit for bit, `f16`
  /// halves the wire and legitimately diverges around the 30th token.
  ///
  /// Nothing dials here: the connection is raised on the next generation, so
  /// an unreachable peer surfaces there, as a generation error.
  @override
  void setPeer({
    required String addr,
    String token = '',
    int split = 0,
    bool head = true,
    String dtype = 'f16',
  }) {
    final setPeer = _setPeer;
    if (setPeer == null) {
      throw StateError('this runtime has no peer ABI (needs cortiq 0.5.70)');
    }
    final config = jsonEncode({
      'addr': addr,
      if (token.isNotEmpty) 'token': token,
      'split': split,
      'head': head,
      'dtype': dtype,
    }).toNativeUtf8();
    try {
      if (setPeer(config) != 0) {
        throw StateError('cortiq_set_peer: ${_lastErrorText()}');
      }
    } finally {
      calloc.free(config);
    }
  }

  /// Goes back to computing locally. Safe on a runtime without the ABI.
  @override
  void clearPeer() => _setPeer?.call(ffi.nullptr);

  /// What the peer is worth right now. Absent fields mean the platform does
  /// not expose them and are left absent — a scheduler that reads a missing
  /// clock as 0 MHz parks a healthy node. Empty when no peer is connected.
  @override
  Map<String, dynamic> peerStats() {
    final peerStats = _peerStats;
    if (peerStats == null) return const {};
    try {
      final ptr = peerStats();
      if (ptr == ffi.nullptr) return const {};
      final decoded = jsonDecode(ptr.toDartString());
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
  }

  /// The runtime's account of the most recent failure on this thread. Only
  /// meaningful straight after a call that reported one.
  String _lastErrorText() {
    final lib = _lib;
    if (lib == null) return 'unknown error';
    try {
      final text = lib
          .lookupFunction<_LastErrorNative, _LastErrorNative>(
            'cortiq_last_error',
          )()
          .toDartString();
      return text.isEmpty ? 'unknown error' : text;
    } catch (_) {
      return 'unknown error';
    }
  }

  @override
  Future<void> unload() async {
    if (_handle == ffi.nullptr) return;
    // A worker isolate dereferences the handle until its blocking call
    // returns, so freeing it mid-generation would be use-after-free.
    _unloading = true;
    cancel();
    await _generations;
    if (_handle != ffi.nullptr) {
      (_decision
          ? _decisionFree!
          : _speech
          ? _sttFree!
          : _free!)(_handle);
      _decision = false;
      _speech = false;
      _handle = ffi.nullptr;
      _loaded = null;
      _poolThreads = null;
      _workerIds = const [];
    }
    _stopWorker();
    _unloading = false;
  }

  /// Fallback transcript for pre-0.3.10 libraries without
  /// cortiq_chat_messages (single user turn through the template).
  static String renderPrompt(List<ChatMessage> messages) {
    if (messages.length == 1 && messages.single.role == ChatRole.user) {
      return messages.single.content;
    }
    final buffer = StringBuffer();
    for (final m in messages) {
      final label = switch (m.role) {
        ChatRole.system => 'System',
        ChatRole.user => 'User',
        ChatRole.assistant => 'Assistant',
        ChatRole.tool => 'Tool',
      };
      buffer.writeln('$label: ${m.content}');
      buffer.writeln();
    }
    buffer.write('Assistant:');
    return buffer.toString();
  }

  /// A non-empty JSON object, or null for `{}` and anything else.
  static Map<String, dynamic>? _jsonObject(String text) {
    try {
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> && decoded.isNotEmpty
          ? decoded
          : null;
    } catch (_) {
      return null;
    }
  }

  void _applyOptions(GenerationRequest request) {
    final setOptions = _setOptions;
    if (setOptions == null || _handle == ffi.nullptr) return;
    final json = jsonEncode({
      // Back to the file's values first: a penalty or a seed of one request
      // is not the next one's (mobile runtime >= 0.9.61).
      'reset': true,
      ...request.sampling,
      'temperature': request.temperature,
      'top_p': request.topP,
      // Sticky per handle, so send it explicitly every time: false hides the
      // <think> block on reasoning templates, true re-enables it (toggling the
      // setting back on must actually stick). Ignored by pre-0.4.1 libraries
      // (unknown key), and by non-reasoning chat templates.
      'enable_thinking': !request.disableThinking,
      // Mobile runtime >= 0.9.43: `calc` and `table` calls are answered there.
      'builtin_tools': request.builtinTools,
    });
    final ptr = json.toNativeUtf8();
    try {
      setOptions(_handle, ptr); // sticky per handle; -1 is non-fatal here
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  Stream<GenerationEvent> generate(GenerationRequest request) {
    if (_decision || _speech || _unloading) {
      return Stream.error(
        StateError(
          _speech
              ? 'a speech model takes audio, not chat'
              : 'Use /v1/decide for a decision model',
        ),
      );
    }
    if (_handle == ffi.nullptr) {
      return Stream.error(StateError('no model loaded'));
    }
    _openTablesFor(request);
    final controller = StreamController<GenerationEvent>();
    _generations = _generations.then(
      (_) => _runGeneration(request, controller),
    );
    return controller.stream;
  }

  /// The runtime answers the tables of one project at a time. A message about
  /// a table of another one opens it first, in the queue ahead of the answer.
  void _openTablesFor(GenerationRequest request) {
    final known = modelMemory;
    if (known == null || !known.tables || request.raw) return;
    if (request.messages.isEmpty ||
        request.messages.last.role != ChatRole.user) {
      return;
    }
    final project = known.projectFor(request.messages.last.content);
    if (project == null || project == known.project) return;
    modelMemory = known.withProject(project);
    unawaited(
      memory({'do': 'project', 'name': project}).catchError((_) {
        // The answer then comes from the model; the next message tries again.
        modelMemory = known;
        return const <String, dynamic>{};
      }),
    );
  }

  static String _messagesJson(GenerationRequest request) {
    final messages =
        request.conversation ??
        [
          for (final m in request.messages)
            {'role': m.role.name, 'content': m.content},
        ];
    final tools = request.tools;
    return jsonEncode(
      tools == null ? messages : {'messages': messages, 'tools': tools},
    );
  }

  Future<void> _runGeneration(
    GenerationRequest request,
    StreamController<GenerationEvent> controller,
  ) async {
    // The model may have been unloaded while this generation waited its turn.
    if (_handle == ffi.nullptr) {
      controller.addError(StateError('no model loaded'));
      await controller.close();
      return;
    }
    final cancelFlag = calloc<ffi.Uint8>();
    _activeCancel = cancelFlag;
    // Options are sticky per handle — apply only once the previous
    // generation has finished, right before ours starts.
    _applyOptions(request);

    final started = DateTime.now();
    final messagesJson = _messagesJson(request);

    final done = Completer<void>();
    final receivePort = ReceivePort();
    var completionTokens = 0;
    int? firstTokenMs;
    var cycleStart = DateTime.now();
    void fail(String message) {
      if (done.isCompleted) return;
      controller.addError(StateError(message));
      controller.close();
      receivePort.close();
      done.complete();
    }

    receivePort.listen((message) {
      switch (message) {
        case final String token:
          completionTokens++;
          firstTokenMs ??= DateTime.now().difference(started).inMilliseconds;
          controller.add(GenerationEvent(delta: token));
          if (completionTokens % _hintCycle == 0) {
            final now = DateTime.now();
            PerformanceHint.report(now.difference(cycleStart));
            cycleStart = now;
          }
        case (
          'done',
          final int count,
          final String route,
          final String tools,
          final String usageText,
        ):
          final elapsed = DateTime.now().difference(started);
          final tokens = count >= 0 ? count : completionTokens;
          // The runtime's routing decision (`x_cortiq_route`): on a hit the
          // reply is a lookup record word for word and count is 0. The file's
          // own memory answers the same way: a card, a table, or a refusal.
          final decided = _jsonObject(route);
          final usage = _jsonObject(usageText);
          final recordId =
              decided?['lookup_hit'] == true || decided?['generated'] == false
              ? decided!['target']?.toString()
              : null;
          controller.add(
            GenerationEvent(
              done: true,
              stats: GenerationStats(
                promptTokens:
                    usage?['prompt_tokens'] as int? ??
                    InferenceEngine.estimatePromptTokens(request),
                cachedTokens: usage?['cached_tokens'] as int? ?? 0,
                completionTokens: tokens,
                tokensPerSecond: elapsed.inMilliseconds > 0
                    ? tokens * 1000 / elapsed.inMilliseconds
                    : 0,
                latencyMs: elapsed.inMilliseconds,
                finishReason: cancelFlag.value != 0
                    ? 'cancelled'
                    : usage?['finish_reason'] as String? ?? 'stop',
                taskUsed: request.task,
                recordId: recordId,
                firstTokenMs: firstTokenMs,
                route: decided,
                tools: _jsonObject(tools),
              ),
            ),
          );
          controller.close();
          receivePort.close();
          if (!done.isCompleted) done.complete();
        case ('error', final String error):
          fail(error);
      }
    });

    // A native crash takes the worker isolate down with it; without this the
    // stream would simply never complete.
    _onWorkerLost = fail;
    // Re-read the pool: the workers register their tids as they come up, and
    // right after cortiq_load only the first of them may be there. Reading
    // once at load time left the hint session covering a single thread out of
    // four — and put that same wrong number in Settings → About. Engine
    // 0.5.33 makes the load wait for all of them; this keeps both honest on
    // anything older.
    if (_workerIds.length < 2) {
      final refreshed = _readWorkerTids();
      if (refreshed.length > _workerIds.length) {
        _workerIds = refreshed;
        _poolThreads = refreshed.length;
      }
    }
    await PerformanceHint.start(_workerIds, _hintCycleTarget);
    cycleStart = DateTime.now();
    try {
      final commands = await _workerCommands();
      commands.send(
        _GenArgs(
          sendPort: receivePort.sendPort,
          handleAddress: _handle.address,
          cancelFlagAddress: cancelFlag.address,
          messagesJson: messagesJson,
          fallbackPrompt: request.raw
              ? request.messages.single.content
              : renderPrompt(request.messages),
          maxTokens: request.maxTokens,
          raw: request.raw,
        ),
      );
    } catch (e) {
      fail('failed to start generation: $e');
    }
    await done.future;
    await PerformanceHint.stop(); // clocks go straight back
    _onWorkerLost = null;
    if (identical(_activeCancel, cancelFlag)) _activeCancel = null;
    calloc.free(cancelFlag);
  }

  /// Tokens per ADPF work cycle, and what a cycle is asked to cost. The
  /// target is deliberately ambitious: a phone rarely does 40 ms a token on a
  /// model worth loading, so the system is being asked for whatever clock it
  /// can spare while a reply streams — and the session closes with it.
  static const _hintCycle = 16;
  static const _hintCycleTarget = Duration(milliseconds: 40 * _hintCycle);

  @override
  void cancel() {
    // The shared byte stops decoding at the next token — which is all an
    // older runtime can offer, and is useless while a long prompt is still
    // prefilling because no token arrives to check it.
    _activeCancel?.value = 1;
    // 0.5.32+ can also break out of the prefill loop. Safe from this
    // isolate: the ABI documents the flag as thread-safe and expects the
    // call from a thread other than the blocked one.
    final cancelNative = _cancelNative;
    // Only a chat handle has a cancel flag; the decision and speech handles
    // are other structs behind the same pointer type.
    if (cancelNative != null &&
        _handle != ffi.nullptr &&
        !_decision &&
        !_speech) {
      cancelNative(_handle);
    }
  }

  @override
  Future<Map<String, dynamic>> decisionRequest(
    String method,
    String path, [
    Map<String, dynamic> body = const {},
  ]) {
    if (!_decision || _unloading) {
      return Future.error(StateError('no decision model loaded'));
    }
    final reply = Completer<Map<String, dynamic>>();
    _generations = _generations.then((_) async {
      final port = ReceivePort();
      final done = Completer<Map<String, dynamic>>();
      _onWorkerLost = (message) {
        if (!done.isCompleted) done.completeError(StateError(message));
      };
      port.listen((message) {
        if (done.isCompleted) return;
        if (message case ('decision', final String value)) {
          try {
            done.complete(jsonDecode(value) as Map<String, dynamic>);
          } catch (e, s) {
            done.completeError(e, s);
          }
        } else if (message case ('error', final String error)) {
          done.completeError(StateError(error));
        }
      });
      try {
        final commands = await _workerCommands();
        commands.send(
          _DecisionArgs(
            port.sendPort,
            _handle.address,
            method,
            path,
            jsonEncode(body),
          ),
        );
        reply.complete(await done.future);
      } catch (e, s) {
        reply.completeError(e, s);
      } finally {
        _onWorkerLost = null;
        port.close();
      }
    });
    return reply.future;
  }

  /// One call to the memory of the loaded file, `{"do": "info"}` and the rest
  /// of `cortiq_memory` in cortiq_ffi.h. Fails with the runtime's own text,
  /// also for a file without a memory.
  @override
  Future<Map<String, dynamic>> memory(Map<String, dynamic> request) async =>
      jsonDecode(await _ask('cortiq_memory', jsonEncode(request)))
          as Map<String, dynamic>;

  @override
  Future<int> countTokens(GenerationRequest request) async {
    if (_lib?.providesSymbol('cortiq_count_tokens') != true) {
      return super.countTokens(request);
    }
    return int.parse(
      await _ask('cortiq_count_tokens', _messagesJson(request)),
    );
  }

  @override
  int get contextLength => _context > 0 ? _context : super.contextLength;
  int _context = 0;

  /// One call of a runtime function that takes the handle and a JSON text.
  Future<String> _ask(String function, String request) {
    if (_decision || _speech || _unloading || _handle == ffi.nullptr) {
      return Future.error(StateError('no chat model loaded'));
    }
    final reply = Completer<String>();
    // Queued behind generations like a decision request: the worker runs one
    // blocking native call at a time, and unload waits on this chain.
    _generations = _generations.then((_) async {
      final port = ReceivePort();
      final done = Completer<String>();
      _onWorkerLost = (message) {
        if (!done.isCompleted) done.completeError(StateError(message));
      };
      port.listen((message) {
        if (done.isCompleted) return;
        if (message case ('asked', final String value)) {
          done.complete(value);
        } else if (message case ('error', final String error)) {
          done.completeError(StateError(error));
        }
      });
      try {
        final commands = await _workerCommands();
        commands.send(
          _AskArgs(port.sendPort, _handle.address, function, request),
        );
        reply.complete(await done.future);
      } catch (e, s) {
        reply.completeError(e, s);
      } finally {
        _onWorkerLost = null;
        port.close();
      }
    });
    return reply.future;
  }

  @override
  Future<TranscriptionResult> transcribe(
    String wavPath, {
    required String language,
    String task = 'transcribe',
    int maxTokens = 200,
    bool trimEncoder = true,
  }) {
    if (!_speech || _unloading || _handle == ffi.nullptr) {
      return Future.error(StateError('no speech model loaded'));
    }
    final reply = Completer<TranscriptionResult>();
    // Queued behind generations like a decision request: the worker runs
    // one blocking native call at a time, and unload waits on this chain.
    _generations = _generations.then((_) async {
      final port = ReceivePort();
      final done = Completer<TranscriptionResult>();
      _onWorkerLost = (message) {
        if (!done.isCompleted) done.completeError(StateError(message));
      };
      port.listen((message) {
        if (done.isCompleted) return;
        if (message case ('transcript', final String value)) {
          try {
            final json = jsonDecode(value) as Map<String, dynamic>;
            done.complete(
              TranscriptionResult(
                text: json['text'] as String? ?? '',
                elapsedMs: (json['elapsed_ms'] as num?)?.toInt() ?? 0,
              ),
            );
          } catch (e, s) {
            done.completeError(e, s);
          }
        } else if (message case ('error', final String error)) {
          done.completeError(StateError(error));
        }
      });
      try {
        final commands = await _workerCommands();
        commands.send(
          _TranscribeArgs(
            port.sendPort,
            _handle.address,
            wavPath,
            jsonEncode({
              'language': language,
              'task': task,
              'max_tokens': maxTokens,
              'trim_encoder': trimEncoder,
            }),
          ),
        );
        reply.complete(await done.future);
      } catch (e, s) {
        reply.completeError(e, s);
      } finally {
        _onWorkerLost = null;
        port.close();
      }
    });
    return reply.future;
  }

  // --- generation worker ---------------------------------------------------

  Future<SendPort>? _worker;
  Isolate? _workerIsolate;
  ReceivePort? _workerEvents;
  void Function(String message)? _onWorkerLost;

  Future<SendPort> _workerCommands() => _worker ??= _startWorker();

  Future<SendPort> _startWorker() async {
    final handshake = ReceivePort();
    // onExit and onError share one port: either means the worker is gone and
    // whoever waits on it — the handshake or a running generation — will
    // never be answered otherwise.
    final events = ReceivePort();
    final ready = Completer<SendPort>();
    handshake.listen((message) {
      if (!ready.isCompleted) ready.complete(message as SendPort);
      handshake.close();
    });
    events.listen((message) {
      _worker = null;
      _workerIsolate = null;
      final reason = message is List
          ? 'generation isolate died: ${message.firstOrNull}'
          : 'generation isolate exited';
      if (!ready.isCompleted) ready.completeError(StateError(reason));
      _onWorkerLost?.call(reason);
      handshake.close();
      events.close();
      if (identical(_workerEvents, events)) _workerEvents = null;
    });
    try {
      _workerIsolate = await Isolate.spawn(
        _generateWorker,
        handshake.sendPort,
        onExit: events.sendPort,
        onError: events.sendPort,
        errorsAreFatal: false,
        debugName: 'cortiq-generate',
      );
    } catch (_) {
      handshake.close();
      events.close();
      _worker = null;
      rethrow;
    }
    _workerEvents = events;
    return ready.future;
  }

  void _stopWorker() {
    _workerIsolate?.kill(priority: Isolate.immediate);
    _workerIsolate = null;
    _workerEvents?.close();
    _workerEvents = null;
    _worker = null;
  }
}

class _DecisionArgs {
  const _DecisionArgs(
    this.sendPort,
    this.handle,
    this.method,
    this.path,
    this.body,
  );
  final SendPort sendPort;
  final int handle;
  final String method, path, body;
}

class _AskArgs {
  const _AskArgs(this.sendPort, this.handle, this.function, this.request);
  final SendPort sendPort;
  final int handle;
  final String function, request;
}

class _TranscribeArgs {
  const _TranscribeArgs(
    this.sendPort,
    this.handle,
    this.wavPath,
    this.optionsJson,
  );
  final SendPort sendPort;
  final int handle;
  final String wavPath, optionsJson;
}

class _GenArgs {
  const _GenArgs({
    required this.sendPort,
    required this.handleAddress,
    required this.cancelFlagAddress,
    required this.messagesJson,
    required this.fallbackPrompt,
    required this.maxTokens,
    this.raw = false,
  });

  final SendPort sendPort;
  final int handleAddress;
  final int cancelFlagAddress;
  final String messagesJson;
  final String fallbackPrompt;
  final int maxTokens;

  /// [fallbackPrompt] is the whole prompt, sent as it is.
  final bool raw;
}

// Long-lived generation worker: streams tokens from the blocking generate
// call, one job at a time (the runtime serializes per handle anyway). The
// token callback executes synchronously on this isolate's thread — the same
// thread the engine pins to the big cores on the first call.
void _generateWorker(SendPort handshake) {
  final jobs = ReceivePort();
  handshake.send(jobs.sendPort);

  final lib = _openLibrary();
  final lastError = lib.lookupFunction<_LastErrorNative, _LastErrorNative>(
    'cortiq_last_error',
  );
  _GenDart gen;
  bool multiTurn;
  try {
    gen = lib.lookupFunction<_GenNative, _GenDart>('cortiq_chat_messages');
    multiTurn = true;
  } catch (_) {
    // pre-0.3.10 library: only the single-turn entry point exists
    gen = lib.lookupFunction<_GenNative, _GenDart>('cortiq_chat');
    multiTurn = false;
  }
  _GenDart? complete;
  try {
    complete = lib.lookupFunction<_GenNative, _GenDart>('cortiq_complete');
  } catch (_) {
    complete = null;
  }
  _LastRouteNative? lastTools;
  try {
    // Mobile runtime >= 0.9.43: what the built-in tools did.
    lastTools = lib.lookupFunction<_LastRouteNative, _LastRouteNative>(
      'cortiq_last_tools',
    );
  } catch (_) {
    lastTools = null;
  }
  _LastRouteNative? lastUsage;
  try {
    // Mobile runtime >= 0.9.61: the counts of the last reply.
    lastUsage = lib.lookupFunction<_LastRouteNative, _LastRouteNative>(
      'cortiq_last_usage',
    );
  } catch (_) {
    lastUsage = null;
  }
  _LastRouteNative? lastRoute;
  try {
    // cortiq-ffi >= 0.8.56: which lookup record (if any) answered.
    lastRoute = lib.lookupFunction<_LastRouteNative, _LastRouteNative>(
      'cortiq_last_route',
    );
  } catch (_) {
    lastRoute = null;
  }

  jobs.listen((message) {
    if (message is _TranscribeArgs) {
      final wav = message.wavPath.toNativeUtf8();
      final options = message.optionsJson.toNativeUtf8();
      try {
        final call = lib
            .lookupFunction<_SttTranscribeNative, _SttTranscribeDart>(
              'cortiq_stt_transcribe',
            );
        final result = call(
          ffi.Pointer.fromAddress(message.handle),
          wav,
          options,
        );
        if (result == ffi.nullptr) {
          throw StateError('transcribe: ${lastError().toDartString()}');
        }
        message.sendPort.send(('transcript', result.toDartString()));
      } catch (e) {
        message.sendPort.send(('error', e.toString()));
      } finally {
        calloc.free(wav);
        calloc.free(options);
      }
      return;
    }
    if (message is _DecisionArgs) {
      final method = message.method.toNativeUtf8();
      final path = message.path.toNativeUtf8();
      final body = message.body.toNativeUtf8();
      try {
        final call = lib.lookupFunction<_DecisionNative, _DecisionDart>(
          'cortiq_decision_request',
        );
        final result = call(
          ffi.Pointer.fromAddress(message.handle),
          method,
          path,
          body,
        );
        if (result == ffi.nullptr) throw StateError('empty decision response');
        message.sendPort.send(('decision', result.toDartString()));
      } catch (e) {
        message.sendPort.send(('error', e.toString()));
      } finally {
        calloc.free(method);
        calloc.free(path);
        calloc.free(body);
      }
      return;
    }
    if (message is _AskArgs) {
      final request = message.request.toNativeUtf8();
      try {
        final handle = ffi.Pointer<ffi.Void>.fromAddress(message.handle);
        final String? answer;
        if (message.function == 'cortiq_count_tokens') {
          final count = lib
              .lookupFunction<
                ffi.Int32 Function(ffi.Pointer<ffi.Void>, ffi.Pointer<Utf8>),
                int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<Utf8>)
              >(message.function)(handle, request);
          answer = count < 0 ? null : '$count';
        } else {
          final result = lib.lookupFunction<_MemoryNative, _MemoryNative>(
            message.function,
          )(handle, request);
          answer = result == ffi.nullptr ? null : result.toDartString();
        }
        if (answer == null) throw StateError(lastError().toDartString());
        message.sendPort.send(('asked', answer));
      } catch (e) {
        message.sendPort.send(('error', e.toString()));
      } finally {
        calloc.free(request);
      }
      return;
    }
    final args = message as _GenArgs;
    final port = args.sendPort;
    try {
      final raw = args.raw && complete != null;
      final payload = multiTurn && !raw
          ? args.messagesJson
          : args.fallbackPrompt;
      final cancelFlag = ffi.Pointer<ffi.Uint8>.fromAddress(
        args.cancelFlagAddress,
      );
      final callback = ffi.NativeCallable<_TokenCbNative>.isolateLocal((
        ffi.Pointer<Utf8> token,
        ffi.Pointer<ffi.Void> user,
      ) {
        port.send(token.toDartString());
        return cancelFlag.value == 0;
      }, exceptionalReturn: false);

      final payloadPtr = payload.toNativeUtf8();
      try {
        final count = (raw ? complete : gen)(
          ffi.Pointer.fromAddress(args.handleAddress),
          payloadPtr,
          args.maxTokens,
          callback.nativeFunction,
          ffi.nullptr,
        );
        if (count < 0 && cancelFlag.value == 0) {
          port.send(('error', 'generate: ${lastError().toDartString()}'));
        } else {
          var route = '{}';
          if (lastRoute != null) {
            final ptr = lastRoute(ffi.Pointer.fromAddress(args.handleAddress));
            if (ptr != ffi.nullptr) route = ptr.toDartString();
          }
          var tools = '{}';
          if (lastTools != null) {
            final ptr = lastTools(ffi.Pointer.fromAddress(args.handleAddress));
            if (ptr != ffi.nullptr) tools = ptr.toDartString();
          }
          var usage = '{}';
          if (lastUsage != null) {
            final ptr = lastUsage(ffi.Pointer.fromAddress(args.handleAddress));
            if (ptr != ffi.nullptr) usage = ptr.toDartString();
          }
          port.send(('done', count, route, tools, usage));
        }
      } finally {
        calloc.free(payloadPtr);
        callback.close();
      }
    } catch (e) {
      port.send(('error', e.toString()));
    }
  });
}
