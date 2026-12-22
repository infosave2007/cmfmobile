import 'dart:math' as math;

import '../../models/chat.dart';
import '../../models/local_model.dart';
import '../../models/model_memory.dart';

/// Sampling / routing parameters for one generation call.
class GenerationRequest {
  const GenerationRequest({
    required this.messages,
    this.temperature = 0.7,
    this.topP = 0.95,
    this.maxTokens = 1024,
    this.task,
    this.disableThinking = false,
    this.raw = false,
    this.builtinTools = false,
    this.conversation,
    this.tools,
    this.sampling = const {},
  });

  final List<ChatMessage> messages;
  final double temperature;
  final double topP;
  final int maxTokens;

  /// CMF task-mask name (routes through the `cortiq.task` extension).
  final String? task;

  /// Turn off reasoning-model thinking (Qwen3/3.5): render the chat template
  /// with `enable_thinking=false` so the model answers directly with no
  /// `<think>` block. Honored by the native engine ≥ 0.4.1.
  final bool disableThinking;

  /// The single message is the whole prompt, turns and all: no chat template
  /// is put around it (`/v1/completions`).
  final bool raw;

  /// The runtime answers the model's `calc` and `table` calls itself and the
  /// model goes on from the result.
  final bool builtinTools;

  /// [messages] in the shape of Chat Completions, with what [ChatMessage] has
  /// no place for: `tool_calls`, `tool_call_id`, `reasoning_content`. Sent
  /// instead of them; the model's own chat template writes it.
  final List<Map<String, dynamic>>? conversation;

  /// The functions of an API client, as it declares them. The template offers
  /// them, the router reads them, and an Embryo reply calls only these.
  final List<Map<String, dynamic>>? tools;

  /// More sampler values of `cortiq_set_options`: `top_k`, `min_p`, `seed`,
  /// `repetition_penalty`, `presence_penalty`. What is absent is the file's.
  final Map<String, num> sampling;
}

/// A streamed generation event. [delta] carries new text; the last event
/// has [done] = true and non-null [stats].
class GenerationEvent {
  const GenerationEvent({this.delta = '', this.done = false, this.stats});

  final String delta;
  final bool done;
  final GenerationStats? stats;
}

/// One speech-to-text result.
class TranscriptionResult {
  const TranscriptionResult({required this.text, required this.elapsedMs});

  final String text;
  final int elapsedMs;
}

/// Abstraction over the local inference runtime.
///
/// [NativeCortiqEngine] binds to the cortiq-engine Rust runtime over FFI
/// when the native library is bundled; [DemoEngine] is a clearly-labeled
/// simulator so the full UI works on simulators and in development.
abstract class InferenceEngine {
  /// True when this engine can actually run models on this device.
  bool get isAvailable;

  /// Engine identifier shown in the UI ("cortiq-native", "demo").
  String get name;

  LocalModel? get loadedModel;

  void setGpu(bool enable) {}

  /// Whether this runtime was built with a GPU backend: true/false when it
  /// can say, null when it offers no way to ask (every build up to and
  /// including v0.5.28 — `cortiq_set_gpu` is accepted there whether or not
  /// anything acts on it). See native/TUNING.md.
  bool? get gpuBackendAvailable => null;

  // --- NPU lane (Android, Snapdragon with Hexagon v68+) --------------------

  /// Ask the runtime for its NPU lane, or switch it off. Applies on the next
  /// load. The runtime measures the lane against the CPU while it reads a
  /// prompt and keeps it only where it is faster.
  void setNpu(bool enable) {}

  /// Where the NPU libraries live (the app's native library directory).
  void configureNpu(String libDir) {}

  /// The lane's state, or null when this runtime has no NPU lane at all.
  NpuStatus? get npuStatus => null;

  /// [threads] sizes the native worker pool (0 = size it to the device's big
  /// cluster); [engineFlags] carries advanced `CMF_*=value` overrides. Both
  /// reach the runtime through the process environment — see
  /// [EngineTuning] — because the C ABI takes neither.
  Future<void> loadModel(
    LocalModel model, {
    int threads = 0,
    String engineFlags = '',
  });

  Future<void> unload();

  bool get supportsDecisions => false;
  bool get isDecisionModel => loadedModel?.meta?.isDecision == true;

  // --- speech-to-text (mobile runtime >= 0.8.56) ---------------------------

  /// True when the runtime carries the Whisper ABI (`cortiq_stt_*`).
  bool get supportsTranscription => false;
  bool get isSpeechModel => loadedModel?.meta?.isSpeechToText == true;

  /// Transcribes one WAV file with the loaded speech model. [language] is a
  /// Whisper code ("en", "ru", …); [task] "transcribe" or "translate";
  /// [maxTokens] bounds each 30 s window; [trimEncoder] runs the encoder over
  /// the audio prefix only (seconds instead of a minute per clip on a phone;
  /// callers pad clips shorter than ~10 s with silence first, or it loops).
  Future<TranscriptionResult> transcribe(
    String wavPath, {
    required String language,
    String task = 'transcribe',
    int maxTokens = 200,
    bool trimEncoder = true,
  }) => Future.error(UnsupportedError('speech-to-text is not available'));

  /// One call to the memory a chat file carries (`cortiq_memory`).
  Future<Map<String, dynamic>> memory(Map<String, dynamic> request) =>
      Future.error(UnsupportedError('no memory in this engine'));

  /// What the loaded file remembers, as [openMemory] last read it.
  ModelMemory? modelMemory;

  /// Reads the memory of the loaded file and opens its tables. Needed after
  /// every load: until a project is named the runtime leaves pasted tables to
  /// the model, which guesses. Null for a file without a memory.
  Future<ModelMemory?> openMemory() async {
    modelMemory = null;
    if (loadedModel?.meta?.hasMemory != true) return null;
    var found = ModelMemory.fromInfo(await memory(const {'do': 'info'}));
    if (found.tables && found.project == null) {
      final project = found.firstProject;
      await memory({'do': 'project', 'name': project});
      found = found.withProject(project);
    }
    return modelMemory = found;
  }

  /// Native service envelope: {status: HTTP status, body: JSON object}.
  Future<Map<String, dynamic>> decisionRequest(
    String method,
    String path, [
    Map<String, dynamic> body = const {},
  ]) => Future.error(UnsupportedError('decision runtime is not available'));

  // --- network split (cortiq-ffi >= 0.5.70) ---------------------------------
  //
  // Defaults say "no": the demo engine has no peer to talk to, and neither
  // does a native runtime older than 0.5.70. Callers check
  // [supportsCompanion] before offering any of it.

  /// True when this runtime can hand layers to a peer, or take them.
  bool get supportsCompanion => false;

  /// Serves this device's copy of [modelPath] to somebody else's coordinator.
  void startWorker({
    required String modelPath,
    required String listen,
    String token = '',
  }) => throw UnsupportedError('this engine cannot serve layers');

  /// Routes every later generation through a peer holding the same file.
  void setPeer({
    required String addr,
    String token = '',
    int split = 0,
    bool head = true,
    String dtype = 'f16',
  }) => throw UnsupportedError('this engine cannot borrow a peer');

  /// Back to computing locally. A no-op where there was never a peer.
  void clearPeer() {}

  /// What the peer costs right now; empty when there is none. Absent keys
  /// mean the platform does not expose them and must not be read as zero.
  Map<String, dynamic> peerStats() => const {};

  /// Streams generated text. Implementations must emit a final event with
  /// done=true and stats filled in (also after cancellation).
  Stream<GenerationEvent> generate(GenerationRequest request);

  /// The positions a conversation with the loaded model may take, 0 when not
  /// known. The engine keeps 32768 at most, whatever the file allows, except
  /// for a Turbo file.
  int get contextLength {
    final meta = loadedModel?.meta;
    if (meta == null) return 0;
    return meta.fixedRows > 0
        ? meta.contextLength
        : math.min(meta.contextLength, 32768);
  }

  /// How many tokens the prompt of [request] takes.
  Future<int> countTokens(GenerationRequest request) async =>
      estimatePromptTokens(request);

  /// Four characters a token, where nothing better is known.
  static int estimatePromptTokens(GenerationRequest request) => request.messages
      .fold(0, (sum, m) => sum + math.max(1, m.content.length ~/ 4));

  /// Cooperatively stops the current generation.
  void cancel();
}

/// State of the runtime's NPU lane (`cortiq_npu_status`).
class NpuStatus {
  const NpuStatus({
    required this.requested,
    required this.available,
    required this.promptVerdict,
    required this.promptNpu,
    required this.promptCpu,
    required this.lanes,
    required this.weightsMb,
    required this.calls,
    required this.fallbacks,
    required this.error,
  });

  factory NpuStatus.fromJson(Map<String, dynamic> j) => NpuStatus(
        requested: j['requested'] == true,
        available: j['available'] == true,
        promptVerdict: switch (j['prompt_verdict']) {
          'npu' => NpuVerdict.npu,
          'cpu' => NpuVerdict.cpu,
          _ => NpuVerdict.untested,
        },
        promptNpu: (j['prompt_npu'] as num?)?.toInt() ?? 0,
        promptCpu: (j['prompt_cpu'] as num?)?.toInt() ?? 0,
        lanes: (j['lanes'] as num?)?.toInt() ?? 0,
        weightsMb: (j['weights_mb'] as num?)?.toInt() ?? 0,
        calls: (j['calls'] as num?)?.toInt() ?? 0,
        fallbacks: (j['fallbacks'] as num?)?.toInt() ?? 0,
        error: (j['error'] as String?) ?? '',
      );

  /// The switch is on.
  final bool requested;

  /// The Hexagon module came up on this device.
  final bool available;

  /// What the runtime's trial decided for reading prompts.
  final NpuVerdict promptVerdict;

  /// The trial's medians: time per prompt token per million weights with
  /// the NPU split and on the CPU alone (same unit; only the ratio matters).
  final int promptNpu;
  final int promptCpu;

  /// How many times faster the measured layers ran with the NPU.
  double get promptSpeedup =>
      promptNpu > 0 && promptCpu > 0 ? promptCpu / promptNpu : 0;

  final int lanes;

  /// Megabytes of weights copied for the DSP.
  final int weightsMb;
  final int calls;
  final int fallbacks;

  /// Why the module is unavailable, when it is.
  final String error;
}

/// What the runtime's trial decided.
enum NpuVerdict { untested, npu, cpu }
