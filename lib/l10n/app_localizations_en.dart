// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Cortiq';

  @override
  String get navChat => 'Chat';

  @override
  String get navModels => 'Models';

  @override
  String get navServer => 'Server';

  @override
  String get navSettings => 'Settings';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionClose => 'Close';

  @override
  String get actionCopy => 'Copy';

  @override
  String get actionSave => 'Save';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionLoad => 'Load';

  @override
  String get copiedToClipboard => 'Copied to clipboard';

  @override
  String get chatEmptyTitle => 'Start a conversation';

  @override
  String get chatEmptyBody =>
      'Everything runs locally on this device — no cloud, no data leaves your phone.';

  @override
  String get chatNoModelTitle => 'No model loaded';

  @override
  String get chatNoModelBody =>
      'Get a model from Hugging Face or import a .cmf file, then load it into the engine.';

  @override
  String get chatGoToModels => 'Open Models';

  @override
  String get chatInputHint => 'Message…';

  @override
  String get chatAttachDocument => 'Attach document';

  @override
  String get chatAttachmentsNotSupported =>
      'This model cannot take document attachments.';

  @override
  String chatAttachmentTooLarge(String limit) {
    return 'File is too large — up to $limit of text is supported.';
  }

  @override
  String get chatAttachmentUnreadable => 'Could not read this file as text.';

  @override
  String get chatStop => 'Stop';

  @override
  String get chatSend => 'Send';

  @override
  String get chatRegenerate => 'Regenerate';

  @override
  String get chatSessions => 'Chats';

  @override
  String get chatNewChat => 'New chat';

  @override
  String get chatRename => 'Rename';

  @override
  String get chatRenameTitle => 'Rename chat';

  @override
  String get chatDeleteChat => 'Delete chat';

  @override
  String get chatDeleteChatConfirm => 'Delete this chat and its history?';

  @override
  String get chatUntitled => 'New chat';

  @override
  String chatSessionTokens(String prompt, String completion) {
    return '$prompt prompt · $completion completion tokens';
  }

  @override
  String get chatModelPickerTitle => 'Model';

  @override
  String get chatModelLoading => 'Loading model…';

  @override
  String engineLoadFailed(String error) {
    return 'Failed to load model: $error';
  }

  @override
  String get chatDemoBadge => 'demo engine';

  @override
  String get chatDemoBanner =>
      'The native cortiq runtime is not bundled in this build — replies are simulated. See native/README.md.';

  @override
  String get chatGenerationError => 'Generation failed';

  @override
  String get chatSuggestion1 => 'Explain how CMF task masks work';

  @override
  String get chatSuggestion2 => 'Summarize the attached document';

  @override
  String get chatSuggestion3 => 'Write a SQL query for monthly revenue';

  @override
  String statsTokensPerSecond(String tps) {
    return '$tps tok/s';
  }

  @override
  String get statsFinishLength => 'cut off at max tokens';

  @override
  String get modelsTitle => 'Models';

  @override
  String get modelsEmptyTitle => 'No models yet';

  @override
  String get modelsEmptyBody =>
      'Download a model from Hugging Face or import a .cmf file from this device.';

  @override
  String get modelsImportFile => 'Import .cmf';

  @override
  String get modelsGetFromHf => 'Hugging Face';

  @override
  String get modelsLoadedBadge => 'loaded';

  @override
  String get modelsLoadIntoEngine => 'Load into engine';

  @override
  String get modelsUnload => 'Unload';

  @override
  String get modelsUnloadHint => 'Frees model memory';

  @override
  String get modelsDeleteTitle => 'Delete model';

  @override
  String modelsDeleteConfirm(String name) {
    return 'Delete \"$name\" from this device?';
  }

  @override
  String get modelsInvalidFile => 'Unreadable CMF file';

  @override
  String modelsImportedSnack(String name) {
    return 'Imported $name';
  }

  @override
  String modelsMetaLayers(int n) {
    return '$n layers';
  }

  @override
  String modelsMetaContext(String n) {
    return '$n ctx';
  }

  @override
  String modelsMetaTasks(int n) {
    return '$n tasks';
  }

  @override
  String get modelsAttachmentsOk => 'documents';

  @override
  String modelsMetaRam(String size) {
    return '~$size RAM';
  }

  @override
  String get memoryWarnTitle => 'Might not fit in memory';

  @override
  String memoryWarnBody(String need, String total) {
    return 'This model needs about $need of RAM to run, but only about $total is usable right now. Loading may fail, run very slowly, or the system may kill the app mid-generation.';
  }

  @override
  String get memoryWarnLoadAnyway => 'Load anyway';

  @override
  String get importTitle => 'Hugging Face';

  @override
  String get importSubtitle =>
      'Search Hugging Face, convert to a local .cmf, and run it on this phone.';

  @override
  String get importSearchPlaceholder => 'Search models (e.g. qwen3, llama)…';

  @override
  String get importFeaturedTitle => 'Recommended';

  @override
  String get importReadyCmfBadge => 'READY CMF';

  @override
  String get importNoResults => 'No models found.';

  @override
  String get importGatedBadge => 'restricted access';

  @override
  String get importGatedHint =>
      'Restricted-access repository: grant access on Hugging Face, then add your token in Settings.';

  @override
  String get importConfigureTitle => 'Configure conversion';

  @override
  String get importOutputName => 'Output name';

  @override
  String get importOutputNameHint => 'Letters, digits, - and _';

  @override
  String get importQuantization => 'Quantization';

  @override
  String get importStartConvert => 'Convert & download';

  @override
  String get importStartedSnack => 'Conversion started';

  @override
  String get importJobsTitle => 'Conversions';

  @override
  String get importNoJobs => 'No conversions yet.';

  @override
  String get importKeepAwakeNote =>
      'The screen stays awake while a conversion is running.';

  @override
  String get importDeleteConfirm =>
      'Delete this conversion and its .cmf file from disk?';

  @override
  String get importShowLog => 'Show log';

  @override
  String get importOnDeviceNote =>
      'On-device conversion supports Q8_ROW, Q8_2F, Q1T, Q1 and F16 (multi-threaded). Repos that already ship .cmf files are downloaded directly — any quantization.';

  @override
  String get quantDesktopOnly => 'desktop / .cmf only';

  @override
  String get importStateRunning => 'running';

  @override
  String get importStateDone => 'done';

  @override
  String get importStateError => 'error';

  @override
  String get importStateCancelled => 'cancelled';

  @override
  String get importPhaseListing => 'listing files';

  @override
  String get importPhaseDownloading => 'downloading';

  @override
  String get importPhaseConverting => 'converting';

  @override
  String get importPhaseQuantizing => 'quantizing';

  @override
  String get importPhaseFinalizing => 'finalizing';

  @override
  String get quantQ8_2fDesc =>
      '8-bit two-field (𝒲×θ) — highest-fidelity quantization; ~2× the size of Q4TP.';

  @override
  String get quantQ8RowDesc =>
      '8-bit per-row — simple, robust. Converts on device.';

  @override
  String get quantQ1tDesc =>
      'Ternary ~2.25–3 bit with an f16 outlier overlay — below q4, training-free. Smallest usable file, largest quality drop. Converts on device.';

  @override
  String get quantQ4Desc =>
      '4-bit block — smallest, lower quality. Needs a .cmf repo or the desktop toolchain.';

  @override
  String get quantVbitDesc =>
      'Variable 3–8 bit — per-expert budgets. Needs a .cmf repo or the desktop toolchain.';

  @override
  String get quantQ1Desc =>
      '1.5-bit — for 1-bit-trained models (Bonsai, BitNet). A 27B model fits in ~5 GB. Converts on device.';

  @override
  String get quantF16Desc =>
      '16-bit — no quantization, large file. Converts on device.';

  @override
  String get serverTitle => 'Server';

  @override
  String get serverSubtitle =>
      'Share the loaded model on your network: chat or decision API, depending on the model.';

  @override
  String get serverStart => 'Start server';

  @override
  String get serverStop => 'Stop server';

  @override
  String get serverStarting => 'Starting…';

  @override
  String get serverRunning => 'Running';

  @override
  String get serverStopped => 'Stopped';

  @override
  String get serverNoModelWarning =>
      'No model loaded. Open Models and load a chat or decision model before sending requests.';

  @override
  String get serverAddresses => 'Addresses';

  @override
  String get serverQrHint => 'Scan from another device to get the base URL';

  @override
  String get serverAuthRequire => 'Require bearer token';

  @override
  String get serverAuthHint =>
      'Clients must send Authorization: Bearer <token>';

  @override
  String get serverAccessToken => 'Access token';

  @override
  String get serverStatRequests => 'Requests';

  @override
  String get serverStatErrors => 'Errors';

  @override
  String get serverStatTokens => 'Tokens';

  @override
  String get serverStatSpeed => 'Avg speed';

  @override
  String get serverStatUptime => 'Uptime';

  @override
  String get serverRecentRequests => 'Recent requests';

  @override
  String get serverNoRequestsYet =>
      'No requests yet. Connect a client using the endpoints below.';

  @override
  String get serverKeepAwakeNote =>
      'The screen stays awake while the server is running.';

  @override
  String get serverEndpointsTitle => 'Endpoints';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'System';

  @override
  String get settingsGeneration => 'Generation';

  @override
  String get settingsTemperature => 'Temperature';

  @override
  String get settingsTopP => 'Top-p';

  @override
  String get settingsMaxTokens => 'Max tokens';

  @override
  String get settingsThreads => 'Threads';

  @override
  String settingsThreadsAuto(int count) {
    return 'Auto ($count)';
  }

  @override
  String get settingsThreadsHint =>
      'How many threads compute. Auto takes the big cores, one thread each; more threads than that only wait for each other. Applied on next model load.';

  @override
  String get settingsUseGpu => 'Use GPU (Vulkan/Metal)';

  @override
  String get settingsUseGpuHint =>
      'Use the device GPU for chat models (applies on next load). The first run may take several minutes to compile and cache shaders. CMF Decision currently uses the CPU on phones.';

  @override
  String get settingsUseGpuNeedsBackend =>
      'Needs a runtime built with the Vulkan/Metal backend — see native/TUNING.md.';

  @override
  String get settingsUseNpu => 'Use NPU (Snapdragon Hexagon)';

  @override
  String get settingsUseNpuHint =>
      'Reads prompts on the phone\'s signal processor together with the CPU (applies on next load). Long prompts and documents are read faster; writing the answer stays on the CPU. Measured on the first long prompt and kept only if faster. Uses extra memory for a copy of part of the weights.';

  @override
  String get settingsNpuOff => 'NPU: off.';

  @override
  String get settingsNpuUntested =>
      'NPU: will be measured on the first long prompt after loading a model.';

  @override
  String get settingsNpuOn => 'NPU: in use for reading prompts.';

  @override
  String settingsNpuFaster(String mb) {
    return 'NPU: in use for reading prompts ($mb MB of weights copied to it).';
  }

  @override
  String get settingsNpuSlower =>
      'NPU: not used — on this phone the CPU alone reads prompts faster.';

  @override
  String settingsNpuUnavailable(String error) {
    return 'NPU: unavailable on this device — $error';
  }

  @override
  String get settingsDisableThinking => 'Disable thinking';

  @override
  String get settingsDisableThinkingHint =>
      'Reasoning models (Qwen3/3.5) answer directly, with no <think> step';

  @override
  String get settingsModelSampling => 'Model\'s own sampling';

  @override
  String get settingsModelSamplingHint =>
      'A file that recommends a temperature is run with it; the sliders above are for the others';

  @override
  String get settingsEngineSection => 'Engine';

  @override
  String get settingsEngineFlags => 'Engine flags (advanced)';

  @override
  String get settingsEngineFlagsHint =>
      'One CMF_KEY=value per line, passed to the runtime on model load. Empty = defaults.';

  @override
  String get settingsServerSection => 'Server';

  @override
  String get settingsServerPort => 'Port';

  @override
  String get settingsServerPortHint => 'Applied on next server start';

  @override
  String get settingsHfSection => 'Hugging Face';

  @override
  String get settingsHfToken => 'Access token';

  @override
  String get settingsHfTokenHint => 'hf_… (for restricted-access models)';

  @override
  String get settingsStorage => 'Storage';

  @override
  String settingsStorageUsage(String size, int count) {
    return '$size in $count models';
  }

  @override
  String get settingsAbout => 'About';

  @override
  String settingsAboutLine(String engine) {
    return 'CMF protocol v2 · engine: $engine';
  }

  @override
  String settingsVersionLine(String version) {
    return 'Cortiq $version';
  }

  @override
  String get navCompanion => 'Split';

  @override
  String get companionTitle => 'Companion';

  @override
  String get companionSubtitle =>
      'Pair this device with a desktop. A split does not make a model faster — a token walks the layers in order — it makes a model possible that would not fit here.';

  @override
  String get companionUnsupported =>
      'This build\'s runtime cannot split; it needs cortiq 0.5.70 or newer.';

  @override
  String get companionWhereTitle => 'Where it computes';

  @override
  String get companionRoleLocal => 'Here';

  @override
  String get companionRoleLocalHint => 'Everything runs on this device.';

  @override
  String get companionRoleDesktop => 'On the desktop';

  @override
  String get companionRoleDesktopHint =>
      'The desktop holds the layers, the head and the sampler; this device keeps the tokenizer and draws the reply. Use it for a model this device cannot hold.';

  @override
  String get companionRoleWorkerHint =>
      'Lend this device\'s memory to a desktop: a span of the model\'s layers is computed here. Worth it only when the model does not fit on the desktop alone.';

  @override
  String get companionAddress => 'Desktop address';

  @override
  String get companionToken => 'Shared token';

  @override
  String get companionTokenHint =>
      'The same string on both devices. Required unless the address is loopback.';

  @override
  String get companionOverCable => 'Cable';

  @override
  String get companionOverWifi => 'Wi-Fi';

  @override
  String get companionWifiWarning =>
      'Over Wi-Fi there is one round trip per token, so the slow tail lands in front of the user: about 9 ms typical but 95 ms at the 99th percentile, against 2.9 ms on a cable. Prefer USB tethering, or compute here.';

  @override
  String get companionCheck => 'Check';

  @override
  String get companionCheckOk => 'The peer answered.';

  @override
  String get companionNeedsModel =>
      'Load the model first — the tokenizer and chat template are read from the local file even when the desktop does the computing.';

  @override
  String get companionServeTitle => 'Serve layers';

  @override
  String get companionWorkerPort => 'Port';

  @override
  String get companionWorkerStart => 'Start serving';

  @override
  String companionWorkerListening(String address) {
    return 'Listening on $address';
  }

  @override
  String get companionWorkerOneWay =>
      'The runtime offers no call to stop the listener, so it runs until the app is closed.';

  @override
  String get companionStatsTitle => 'The peer right now';

  @override
  String get companionStatClock => 'CPU clock';

  @override
  String get companionStatTemp => 'Temperature';

  @override
  String get companionStatMemory => 'Memory free';

  @override
  String get companionStatThreads => 'Worker threads';

  @override
  String get companionStatPlatform => 'Platform';

  @override
  String get companionStatUnknown => 'not reported';

  @override
  String get companionClockWarning =>
      'The peer is running well below its clock range. A worker that computes briefly and then waits on the socket never convinces the governor to speed up, which measured as about half the throughput.';

  @override
  String get companionSameModel =>
      'Both devices must hold the same .cmf file. The handshake compares it and refuses a stranger, so a mismatch fails loudly instead of producing nonsense.';

  @override
  String get companionWireNote =>
      'Both sides must run the same engine version. The handshake compares the wire version and says so when they differ.';

  @override
  String get companionTokenClearText =>
      'The token travels in clear text. Use a cable, or a network you trust.';

  @override
  String get companionErrorAddress =>
      'The address must be host:port, for example 192.168.1.5:9911.';

  @override
  String get companionPeerUnreachable =>
      'The desktop is not answering — stopped, or the cable or network is gone.';

  @override
  String get companionPeerWireVersion =>
      'The desktop runs a different engine version. Both sides have to be updated.';

  @override
  String get companionPeerModelMismatch =>
      'The desktop holds a different model file. Both sides need the same .cmf.';

  @override
  String get companionPeerFailed => 'The desktop could not finish the reply.';

  @override
  String companionStatusActive(String address) {
    return 'Computing on $address';
  }

  @override
  String companionStatusUnchecked(String address) {
    return 'Set to $address, not checked yet';
  }

  @override
  String get companionStatusBroken => 'Desktop unavailable';

  @override
  String get companionDisconnect => 'Disconnect';

  @override
  String get chatComputeHere => 'Compute here';

  @override
  String get quantQ4tpDesc =>
      'Recommended: 4-bit tiles on a per-row scale ladder — the best quality/size point, same format the desktop tools produce.';

  @override
  String get quantQ2tpDesc =>
      '2/4-bit MoE profile: gate/up experts at 2-bit, everything else q4tp. On a dense model this is plain q4tp.';

  @override
  String get importCheckingRepo => 'Checking what the repo ships…';

  @override
  String get importReadyCmfTitle => 'Ready CMF — no conversion';

  @override
  String get importReadyCmfBody =>
      'This repo ships a ready .cmf file. It downloads as-is, keeping the quantization it was built with.';

  @override
  String get importDownloadButton => 'Download';

  @override
  String importDownloadSize(String size) {
    return 'Download: $size';
  }

  @override
  String importEstimatedOutput(String size) {
    return '≈ $size';
  }

  @override
  String get importEstimateNote =>
      'Output sizes are estimates: embeddings and norms stay f16 in every profile.';

  @override
  String get importTooBigBadge => 'larger than device RAM';

  @override
  String get importTabReady => 'Ready';

  @override
  String get importTabConvert => 'From HF';

  @override
  String get decisionTitle => 'Decisions';

  @override
  String get decisionSubtitle =>
      'Choose a skill. Describe the request. Get a decision, not a generated answer.';

  @override
  String get decisionSkill => 'Skill';

  @override
  String get decisionInput => 'Request text';

  @override
  String get decisionExample => 'Use example';

  @override
  String get decisionPolicy => 'Decision policy';

  @override
  String get decisionBalanced => 'Balanced';

  @override
  String get decisionCareful => 'Abstain when uncertain';

  @override
  String get decisionBestEffort => 'Allow uncertain decisions';

  @override
  String get decisionRun => 'Decide';

  @override
  String get decisionAccepted => 'Decision accepted';

  @override
  String get decisionAbstained => 'Not confident enough';

  @override
  String get decisionAbstainBody =>
      'No reliable decision. Try a clearer request or a different skill.';

  @override
  String get decisionConfidence => 'Confidence score';

  @override
  String get decisionTotal => 'Total time';

  @override
  String get decisionResonance => 'Resonance time';

  @override
  String get decisionExplain => 'Why this decision?';

  @override
  String get decisionErrorHelp =>
      'Lower reconstruction error means a closer match. Confidence is not a measured accuracy percentage.';

  @override
  String get decisionCopy => 'Copy JSON';

  @override
  String get decisionOffline =>
      'Local decisions stay on your phone. Only an explicitly confirmed oracle request sends text to your provider. Import your own skills as a CMF Decision file built with Cortiq 0.8+.';

  @override
  String get oracleTitle => 'Oracle';

  @override
  String get oracleDescription =>
      'An optional OpenAI-compatible API for cases the local skill cannot confidently decide. Every request needs your confirmation.';

  @override
  String get oracleEnabled => 'Enable manual oracle';

  @override
  String get oracleModel => 'Model ID';

  @override
  String get oracleKeyHelp =>
      'The key stays in encrypted device storage. No key is shared over the phone API.';

  @override
  String get oracleSave => 'Save';

  @override
  String get oracleDelete => 'Delete key and reset';

  @override
  String get oracleAsk => 'Ask oracle';

  @override
  String get oracleConfirm =>
      'Send this request and the skill rubric to the selected provider? This may incur API charges.';

  @override
  String get oracleAnswer => 'Oracle answer';

  @override
  String get oracleNotTraining =>
      'External answer, not a local decision. Does not retrain the model.';

  @override
  String get oracleManual => 'Off by default · confirmation per request';

  @override
  String get modelKindDecision => 'Decisions';

  @override
  String get modelKindChat => 'Chat';

  @override
  String get modelDecisionHelp =>
      'Chooses a label or abstains. Does not write chat replies.';

  @override
  String get modelChatHelp => 'Generates text and answers messages.';

  @override
  String get modelOpenDecisions => 'Open decisions';

  @override
  String get skillBanking => 'Banking support';

  @override
  String get skillAssistant => 'Assistant requests';

  @override
  String get skillCommands => 'Device commands';

  @override
  String get oracleApiUrl => 'API base URL';

  @override
  String get oracleApiKey => 'API key';

  @override
  String get oracleStorageError => 'Secure storage is unavailable. Try again.';

  @override
  String get oracleUrlError =>
      'Use an HTTPS base URL without credentials, query parameters or a fragment.';

  @override
  String get oracleModelError => 'Enter a model ID (up to 200 characters).';

  @override
  String get oracleKeyError => 'Enter an API key without spaces.';

  @override
  String get oracleRequestError =>
      'Could not get an oracle answer. Check your connection and API settings.';

  @override
  String oracleHttpError(int status) {
    return 'Provider returned HTTP $status. Check your API key, model ID and account balance.';
  }

  @override
  String get oracleInvalidResponse =>
      'The oracle answer did not match the skill’s allowed results and was not accepted.';

  @override
  String get decisionFailed =>
      'Could not get a local decision. Check that a CMF Decision model and skill are loaded.';

  @override
  String get modelKindSkill => 'Skill add-on';

  @override
  String get modelKindAddon => 'Add-on';

  @override
  String get modelSkillHelp =>
      'An add-on for a base chat model, not a standalone model. It cannot be opened as Chat or Decisions.';

  @override
  String get modelKindSpeech => 'Speech-to-text';

  @override
  String get modelSpeechHelp =>
      'Turns speech into text on this device. Load it, then dictate into the microphone in Chat or transcribe a WAV file.';

  @override
  String get chatSpeechHint => 'Tap the microphone and speak';

  @override
  String get chatRecordStart => 'Record';

  @override
  String get chatRecordStop => 'Stop recording';

  @override
  String chatRecording(String seconds) {
    return 'Recording… $seconds s';
  }

  @override
  String get chatTranscribing => 'Transcribing… this can take up to a minute';

  @override
  String chatVoiceNote(String seconds) {
    return 'Voice note · $seconds s';
  }

  @override
  String get chatMicDenied =>
      'Microphone access was denied. Allow it in the system settings.';

  @override
  String get chatRecordingTooShort => 'The recording is too short.';

  @override
  String get chatAttachAudio => 'Transcribe a WAV file';

  @override
  String get chatAudioUnreadable => 'This is not a WAV file the app can read.';

  @override
  String statsAudio(String seconds) {
    return '$seconds s of audio';
  }

  @override
  String statsRecord(String id) {
    return 'record $id';
  }

  @override
  String get chatReport => 'Report this AI reply';

  @override
  String get reportTitle => 'Report an AI reply';

  @override
  String get reportIntro =>
      'This reply was written by an AI model running on your device. If it is offensive, dangerous or otherwise inappropriate, tell us: reports show us which models misbehave, so we can remove or flag them in the catalog and improve filtering.';

  @override
  String get reportReasonSexual => 'Sexual content';

  @override
  String get reportReasonHateful => 'Hate or discrimination';

  @override
  String get reportReasonViolent => 'Violence or dangerous acts';

  @override
  String get reportReasonSelfHarm => 'Self-harm or suicide';

  @override
  String get reportReasonHarassment => 'Insults or harassment';

  @override
  String get reportReasonIllegal => 'Illegal activity';

  @override
  String get reportReasonMisinformation => 'False or misleading information';

  @override
  String get reportReasonOther => 'Something else';

  @override
  String get reportComment => 'Comment (optional)';

  @override
  String get reportIncludePrompt => 'Include my previous message';

  @override
  String get reportDisclosure =>
      'Sent to the developer: the text of this reply, the model\'s name, the app version, your comment and, if ticked, your previous message. Nothing else from your chats or files.';

  @override
  String get reportSend => 'Send';

  @override
  String get reportSent =>
      'Thank you, the report was sent. The reply is hidden.';

  @override
  String get reportQueued =>
      'The report is saved and will be sent when you are online. The reply is hidden.';

  @override
  String get reportedReplyHidden => 'You reported this reply; it is hidden.';

  @override
  String get reportedReplyShow => 'Show';

  @override
  String get reportedReplyHide => 'Hide';

  @override
  String get chatReasoning => 'Reasoning';

  @override
  String get chatThinking => 'Thinking…';

  @override
  String statsFirstToken(String seconds) {
    return 'first token $seconds s';
  }

  @override
  String get toolNotRun =>
      'The model asks for this tool; the app does not run it.';

  @override
  String get memoryTitle => 'Model memory';

  @override
  String get memoryNote =>
      'Tables and answers are kept inside the model file as plain text. Deleting the model or downloading it again erases them.';

  @override
  String get memoryTables => 'Tables';

  @override
  String get memoryCards => 'Exact answers';

  @override
  String get memoryTeach => 'Teach a table';

  @override
  String get memoryAddCard => 'Add an answer';

  @override
  String get memoryCardHint =>
      'The model gives this answer word for word when a message is exactly this question.';

  @override
  String get memoryCardQuestion => 'Question';

  @override
  String get memoryCardAnswer => 'Answer';

  @override
  String get memoryLessonQuestion => 'Question about the table';

  @override
  String get memoryLessonQuestionHint =>
      'In English or Russian, for example: Which hall has the most seats?';

  @override
  String get memoryLessonTable => 'Table (CSV)';

  @override
  String get memoryLessonTableHint =>
      'The header has id and two columns. Row names and column names are in Latin letters, values are whole numbers up to 1,000,000.';

  @override
  String get memoryNames => 'What to call it';

  @override
  String get memoryNamesHint =>
      'The model needs the names in both languages to recognise questions. All four must differ.';

  @override
  String get memorySwap => 'Swap the columns';

  @override
  String get memoryNameEntity => 'What one row is';

  @override
  String memoryNameColumn(String column) {
    return 'Column $column';
  }

  @override
  String memoryNameMul(String a, String b) {
    return '$a × $b, all together';
  }

  @override
  String get memoryCheck => 'Check';

  @override
  String get memoryIsRight => 'Is this answer right?';

  @override
  String get memoryYes => 'Yes, remember it';

  @override
  String get memoryNo => 'No';

  @override
  String get memoryReword =>
      'Nothing was saved. Ask the question in other words, name the column in it, and check again.';

  @override
  String memoryNewWords(String words) {
    return 'New words it will understand: $words';
  }

  @override
  String get memoryUnread =>
      'The question could not be read. Ask about one column in simple words, without conditions.';

  @override
  String get memorySaved => 'Saved in the model file';

  @override
  String get memoryKnown => 'The model already knows this';

  @override
  String get memoryFailed => 'Could not save';

  @override
  String memoryRemoveConfirm(String name) {
    return 'Remove “$name” from the model?';
  }

  @override
  String get memoryEraseWarning =>
      'The tables and answers saved in this model will be erased with it.';

  @override
  String get memoryReplaceTitle => 'Replace the model?';

  @override
  String memoryReplaceBody(String name) {
    return '$name is already on this device. The new file comes without the tables and answers you added to it.';
  }

  @override
  String get memoryReplace => 'Replace';

  @override
  String get memoryUnknownTable =>
      'The model has not been taught this table, so the answer may be a guess.';

  @override
  String get memoryTeachThis => 'Teach this table';

  @override
  String get memoryPickColumn => 'What should be counted?';

  @override
  String get memoryOpSum => 'total';

  @override
  String get memoryOpMax => 'largest value';

  @override
  String get memoryOpMin => 'smallest value';

  @override
  String get memoryOpArgmax => 'which has the most';

  @override
  String get memoryOpArgmin => 'which has the least';

  @override
  String get statsCard => 'exact answer';

  @override
  String get statsTable => 'computed from the table';

  @override
  String get statsNoAnswer => 'no answer';
}
