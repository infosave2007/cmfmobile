// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Cortiq';

  @override
  String get navChat => '聊天';

  @override
  String get navModels => '模型';

  @override
  String get navServer => '服务器';

  @override
  String get navSettings => '设置';

  @override
  String get actionCancel => '取消';

  @override
  String get actionDelete => '删除';

  @override
  String get actionClose => '关闭';

  @override
  String get actionCopy => '复制';

  @override
  String get actionSave => '保存';

  @override
  String get actionRetry => '重试';

  @override
  String get actionLoad => '加载';

  @override
  String get copiedToClipboard => '已复制到剪贴板';

  @override
  String get chatEmptyTitle => '开始对话';

  @override
  String get chatEmptyBody => '一切都在本设备上本地运行——无需云端,数据不会离开手机。';

  @override
  String get chatNoModelTitle => '未加载模型';

  @override
  String get chatNoModelBody => '从 Hugging Face 获取模型或导入 .cmf 文件,然后加载到引擎中。';

  @override
  String get chatGoToModels => '打开模型页';

  @override
  String get chatInputHint => '输入消息…';

  @override
  String get chatAttachDocument => '附加文档';

  @override
  String get chatAttachmentsNotSupported => '该模型不支持文档附件。';

  @override
  String chatAttachmentTooLarge(String limit) {
    return '文件过大——最多支持 $limit 的文本。';
  }

  @override
  String get chatAttachmentUnreadable => '无法将此文件读取为文本。';

  @override
  String get chatStop => '停止';

  @override
  String get chatSend => '发送';

  @override
  String get chatRegenerate => '重新生成';

  @override
  String get chatSessions => '会话';

  @override
  String get chatNewChat => '新对话';

  @override
  String get chatRename => '重命名';

  @override
  String get chatRenameTitle => '重命名对话';

  @override
  String get chatDeleteChat => '删除对话';

  @override
  String get chatDeleteChatConfirm => '删除此对话及其历史记录?';

  @override
  String get chatUntitled => '新对话';

  @override
  String chatSessionTokens(String prompt, String completion) {
    return '提示 $prompt · 生成 $completion token';
  }

  @override
  String get chatModelPickerTitle => '模型';

  @override
  String get chatModelLoading => '正在加载模型…';

  @override
  String engineLoadFailed(String error) {
    return '模型加载失败：$error';
  }

  @override
  String get chatDemoBadge => '演示引擎';

  @override
  String get chatDemoBanner =>
      '此构建未包含原生 cortiq 运行时——回复为模拟内容。详见 native/README.md。';

  @override
  String get chatGenerationError => '生成失败';

  @override
  String get chatSuggestion1 => '解释 CMF 任务掩码的工作原理';

  @override
  String get chatSuggestion2 => '总结所附文档';

  @override
  String get chatSuggestion3 => '写一条按月统计营收的 SQL 查询';

  @override
  String statsTokensPerSecond(String tps) {
    return '$tps tok/s';
  }

  @override
  String get statsFinishLength => '已达最大 token 数被截断';

  @override
  String get modelsTitle => '模型';

  @override
  String get modelsEmptyTitle => '暂无模型';

  @override
  String get modelsEmptyBody => '从 Hugging Face 下载模型,或从本设备导入 .cmf 文件。';

  @override
  String get modelsImportFile => '导入 .cmf';

  @override
  String get modelsGetFromHf => 'Hugging Face';

  @override
  String get modelsLoadedBadge => '已加载';

  @override
  String get modelsLoadIntoEngine => '加载到引擎';

  @override
  String get modelsUnload => '卸载';

  @override
  String get modelsUnloadHint => '释放模型占用的内存';

  @override
  String get modelsDeleteTitle => '删除模型';

  @override
  String modelsDeleteConfirm(String name) {
    return '从本设备删除“$name”?';
  }

  @override
  String get modelsInvalidFile => '无法读取的 CMF 文件';

  @override
  String modelsImportedSnack(String name) {
    return '已导入 $name';
  }

  @override
  String modelsMetaLayers(int n) {
    return '$n 层';
  }

  @override
  String modelsMetaContext(String n) {
    return '$n 上下文';
  }

  @override
  String modelsMetaTasks(int n) {
    return '$n 个任务';
  }

  @override
  String get modelsAttachmentsOk => '文档';

  @override
  String modelsMetaRam(String size) {
    return '约 $size RAM';
  }

  @override
  String get memoryWarnTitle => '内存可能不足';

  @override
  String memoryWarnBody(String need, String total) {
    return '运行此模型约需 $need 内存，但当前仅有约 $total 可用。加载可能失败、运行极慢，或系统可能在生成过程中终止应用。';
  }

  @override
  String get memoryWarnLoadAnyway => '仍要加载';

  @override
  String get importTitle => 'Hugging Face';

  @override
  String get importSubtitle => '搜索 Hugging Face,转换为本地 .cmf,并在这台手机上运行。';

  @override
  String get importSearchPlaceholder => '搜索模型(如 qwen3、llama)…';

  @override
  String get importFeaturedTitle => '推荐';

  @override
  String get importReadyCmfBadge => '现成 CMF';

  @override
  String get importNoResults => '未找到模型。';

  @override
  String get importGatedBadge => '访问受限';

  @override
  String get importGatedHint => '此仓库访问受限：请先在 Hugging Face 上获取访问权限，再在设置中添加令牌。';

  @override
  String get importConfigureTitle => '配置转换';

  @override
  String get importOutputName => '输出名称';

  @override
  String get importOutputNameHint => '字母、数字、- 和 _';

  @override
  String get importQuantization => '量化';

  @override
  String get importStartConvert => '转换并下载';

  @override
  String get importStartedSnack => '转换已开始';

  @override
  String get importJobsTitle => '转换任务';

  @override
  String get importNoJobs => '暂无转换任务。';

  @override
  String get importKeepAwakeNote => '转换期间屏幕保持常亮。';

  @override
  String get importDeleteConfirm => '删除此转换任务及其磁盘上的 .cmf 文件?';

  @override
  String get importShowLog => '查看日志';

  @override
  String get importOnDeviceNote =>
      '设备端转换支持 Q8_ROW、Q8_2F、Q1T、Q1 和 F16（多线程）。已包含 .cmf 文件的仓库将直接下载——任何量化格式均可。';

  @override
  String get quantDesktopOnly => '仅桌面 / .cmf';

  @override
  String get importStateRunning => '进行中';

  @override
  String get importStateDone => '已完成';

  @override
  String get importStateError => '出错';

  @override
  String get importStateCancelled => '已取消';

  @override
  String get importPhaseListing => '正在列出文件';

  @override
  String get importPhaseDownloading => '正在下载';

  @override
  String get importPhaseConverting => '正在转换';

  @override
  String get importPhaseQuantizing => '正在量化';

  @override
  String get importPhaseFinalizing => '正在完成';

  @override
  String get quantQ8_2fDesc => '8 位双域（𝒲×θ）——保真度最高的量化；体积约为 Q4TP 的 2 倍。';

  @override
  String get quantQ8RowDesc => '8 位按行量化——简单可靠。可在设备上转换。';

  @override
  String get quantQ1tDesc =>
      '三值 ~2.25–3 位，带 f16 离群值叠加层——低于 q4，免训练。可用文件最小，质量损失最大。可在设备上转换。';

  @override
  String get quantQ4Desc => '4 位分块——体积最小,质量较低。需要 .cmf 仓库或桌面工具链。';

  @override
  String get quantVbitDesc => '3–8 位可变——按专家分配位宽。需要 .cmf 仓库或桌面工具链。';

  @override
  String get quantQ1Desc =>
      '1.5 位——适用于 1 位训练的模型(Bonsai、BitNet)。27B 模型仅需约 5 GB。可在设备上转换。';

  @override
  String get quantF16Desc => '16 位——不量化,文件较大。可在设备上转换。';

  @override
  String get serverTitle => '服务器';

  @override
  String get serverSubtitle => '通过网络共享已加载的模型：根据模型类型提供聊天或决策 API。';

  @override
  String get serverStart => '启动服务器';

  @override
  String get serverStop => '停止服务器';

  @override
  String get serverStarting => '正在启动…';

  @override
  String get serverRunning => '运行中';

  @override
  String get serverStopped => '已停止';

  @override
  String get serverNoModelWarning => '未加载模型。请打开“模型”页，加载聊天或决策模型后再发送请求。';

  @override
  String get serverAddresses => '地址';

  @override
  String get serverQrHint => '用其他设备扫码获取基础 URL';

  @override
  String get serverAuthRequire => '要求 bearer token';

  @override
  String get serverAuthHint => '客户端须发送 Authorization: Bearer <token>';

  @override
  String get serverAccessToken => '访问 token';

  @override
  String get serverStatRequests => '请求';

  @override
  String get serverStatErrors => '错误';

  @override
  String get serverStatTokens => 'Token 数';

  @override
  String get serverStatSpeed => '平均速度';

  @override
  String get serverStatUptime => '运行时长';

  @override
  String get serverRecentRequests => '最近请求';

  @override
  String get serverNoRequestsYet => '暂无请求，请通过下方端点连接客户端。';

  @override
  String get serverKeepAwakeNote => '服务器运行期间屏幕保持常亮。';

  @override
  String get serverEndpointsTitle => '接口端点';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsAppearance => '外观';

  @override
  String get settingsTheme => '主题';

  @override
  String get settingsThemeSystem => '跟随系统';

  @override
  String get settingsThemeLight => '浅色';

  @override
  String get settingsThemeDark => '深色';

  @override
  String get settingsLanguage => '语言';

  @override
  String get settingsLanguageSystem => '跟随系统';

  @override
  String get settingsGeneration => '生成';

  @override
  String get settingsTemperature => '温度';

  @override
  String get settingsTopP => 'Top-p';

  @override
  String get settingsMaxTokens => '最大 token 数';

  @override
  String get settingsThreads => 'CPU 线程数';

  @override
  String settingsThreadsAuto(int count) {
    return '自动（$count）';
  }

  @override
  String get settingsThreadsHint =>
      '参与计算的线程数。自动模式占用大核，每核一个线程；更多线程只会互相等待。下次加载模型时生效。';

  @override
  String get settingsUseGpu => '使用 GPU (Vulkan/Metal)';

  @override
  String get settingsUseGpuHint =>
      '为聊天模型使用设备 GPU（下次加载时生效）。首次运行可能需要几分钟来编译并缓存着色器。CMF Decision 目前在手机上使用 CPU。';

  @override
  String get settingsUseGpuNeedsBackend =>
      '需要带 Vulkan/Metal 后端的引擎构建，详见 native/TUNING.md。';

  @override
  String get settingsUseNpu => '使用 NPU（Snapdragon Hexagon）';

  @override
  String get settingsUseNpuHint =>
      '与 CPU 一起在手机的信号处理器上读取提示词（下次加载时生效）。长提示词和文档读取更快；回答仍由 CPU 生成。在第一个长提示词时测量，只有更快时才保持开启。需要额外内存存放部分权重的副本。';

  @override
  String get settingsNpuOff => 'NPU：已关闭。';

  @override
  String get settingsNpuUntested => 'NPU：将在加载模型后的第一个长提示词时测量。';

  @override
  String get settingsNpuOn => 'NPU：正用于读取提示词。';

  @override
  String settingsNpuFaster(String mb) {
    return 'NPU：正用于读取提示词（已复制 $mb MB 权重）。';
  }

  @override
  String get settingsNpuSlower => 'NPU：未使用 — 在这部手机上仅用 CPU 读取提示词更快。';

  @override
  String settingsNpuUnavailable(String error) {
    return 'NPU：此设备不可用 — $error';
  }

  @override
  String get settingsDisableThinking => '禁用思考';

  @override
  String get settingsDisableThinkingHint =>
      '推理模型（Qwen3/3.5）直接作答，不输出 <think> 步骤';

  @override
  String get settingsModelSampling => '使用模型自带的采样设置';

  @override
  String get settingsModelSamplingHint => '文件推荐了温度时按推荐值运行；上面的滑块用于其他模型';

  @override
  String get settingsEngineSection => '引擎';

  @override
  String get settingsEngineFlags => '引擎参数（高级）';

  @override
  String get settingsEngineFlagsHint =>
      '每行一个 CMF_KEY=value，加载模型时传给运行时。留空则使用默认值。';

  @override
  String get settingsServerSection => '服务器';

  @override
  String get settingsServerPort => '端口';

  @override
  String get settingsServerPortHint => '下次启动服务器时生效';

  @override
  String get settingsHfSection => 'Hugging Face';

  @override
  String get settingsHfToken => '访问 token';

  @override
  String get settingsHfTokenHint => 'hf_…（用于访问受限的模型）';

  @override
  String get settingsStorage => '存储';

  @override
  String settingsStorageUsage(String size, int count) {
    return '$count 个模型,共 $size';
  }

  @override
  String get settingsAbout => '关于';

  @override
  String settingsAboutLine(String engine) {
    return 'CMF 协议 v2 · 引擎:$engine';
  }

  @override
  String settingsVersionLine(String version) {
    return 'Cortiq $version';
  }

  @override
  String get navCompanion => '拆分';

  @override
  String get companionTitle => '协同';

  @override
  String get companionSubtitle =>
      '将本机与桌面端配对。拆分并不会让模型更快——一个词元要按顺序走完所有层——它让本机放不下的模型成为可能。';

  @override
  String get companionUnsupported => '此版本的运行时不支持拆分，需要 cortiq 0.5.70 或更新版本。';

  @override
  String get companionWhereTitle => '在哪里计算';

  @override
  String get companionRoleLocal => '本机';

  @override
  String get companionRoleLocalHint => '全部在本机运行。';

  @override
  String get companionRoleDesktop => '桌面端';

  @override
  String get companionRoleDesktopHint =>
      '桌面端持有各层、输出头和采样器；本机只保留分词器并显示回复。适用于本机放不下的模型。';

  @override
  String get companionRoleWorkerHint =>
      '把本机内存借给桌面端：模型的一段层在这里计算。只有当模型在桌面端单独放不下时才值得。';

  @override
  String get companionAddress => '桌面端地址';

  @override
  String get companionToken => '共享令牌';

  @override
  String get companionTokenHint => '两台设备上必须是同一字符串。除回环地址外均为必填。';

  @override
  String get companionOverCable => '数据线';

  @override
  String get companionOverWifi => 'Wi-Fi';

  @override
  String get companionWifiWarning =>
      '走 Wi-Fi 时每个词元都要往返一次，用户看到的正是长尾：典型约 9 毫秒，但第 99 百分位为 95 毫秒，而数据线只有 2.9 毫秒。建议使用 USB 网络共享，或就在本机计算。';

  @override
  String get companionCheck => '检查';

  @override
  String get companionCheckOk => '对端已响应。';

  @override
  String get companionNeedsModel => '请先加载模型：即使由桌面端计算，分词器和聊天模板也从本地文件读取。';

  @override
  String get companionServeTitle => '提供层';

  @override
  String get companionWorkerPort => '端口';

  @override
  String get companionWorkerStart => '开始提供';

  @override
  String companionWorkerListening(String address) {
    return '正在监听 $address';
  }

  @override
  String get companionWorkerOneWay => '运行时没有停止监听的接口，它会一直运行到应用关闭。';

  @override
  String get companionStatsTitle => '对端当前状态';

  @override
  String get companionStatClock => 'CPU 频率';

  @override
  String get companionStatTemp => '温度';

  @override
  String get companionStatMemory => '可用内存';

  @override
  String get companionStatThreads => '工作线程';

  @override
  String get companionStatPlatform => '平台';

  @override
  String get companionStatUnknown => '未提供';

  @override
  String get companionClockWarning =>
      '对端运行频率远低于其上限。一个只计算几毫秒随后就在套接字上等待的工作进程，永远说服不了调频策略升频——实测约为一半的吞吐量。';

  @override
  String get companionSameModel =>
      '两台设备必须持有同一个 .cmf 文件。握手会进行比对并拒绝不匹配的文件，因此不一致会明确报错，而不是产生乱码。';

  @override
  String get companionWireNote => '两端必须运行同一引擎版本。握手会比对协议版本，不一致时会明确说明。';

  @override
  String get companionTokenClearText => '令牌以明文传输。请使用数据线或可信网络。';

  @override
  String get companionErrorAddress => '地址必须为 host:port 形式，例如 192.168.1.5:9911。';

  @override
  String get companionPeerUnreachable => '桌面端没有响应——已停止，或数据线、网络断开。';

  @override
  String get companionPeerWireVersion => '桌面端的引擎版本不同，两端都需要更新。';

  @override
  String get companionPeerModelMismatch => '桌面端持有的模型文件不同，两端需要同一个 .cmf。';

  @override
  String get companionPeerFailed => '桌面端未能完成回复。';

  @override
  String companionStatusActive(String address) {
    return '正在 $address 计算';
  }

  @override
  String companionStatusUnchecked(String address) {
    return '已设为 $address，尚未检查';
  }

  @override
  String get companionStatusBroken => '桌面端不可用';

  @override
  String get companionDisconnect => '断开';

  @override
  String get chatComputeHere => '在本机计算';

  @override
  String get quantQ4tpDesc => '推荐：按行比例阶梯的 4 位分块——质量与体积的最佳平衡，与桌面工具产出的格式相同。';

  @override
  String get quantQ2tpDesc =>
      'MoE 2/4 位方案：gate/up 专家用 2 位，其余用 q4tp。稠密模型上等同于纯 q4tp。';

  @override
  String get importCheckingRepo => '正在检查仓库内容…';

  @override
  String get importReadyCmfTitle => '现成 CMF——无需转换';

  @override
  String get importReadyCmfBody => '该仓库提供现成的 .cmf 文件，将按原样下载，保留其构建时的量化。';

  @override
  String get importDownloadButton => '下载';

  @override
  String importDownloadSize(String size) {
    return '下载：$size';
  }

  @override
  String importEstimatedOutput(String size) {
    return '≈ $size';
  }

  @override
  String get importEstimateNote => '输出大小为估算值：嵌入层和归一化层在所有方案中都保持 f16。';

  @override
  String get importTooBigBadge => '超出设备内存';

  @override
  String get importTabReady => '现成';

  @override
  String get importTabConvert => '从 HF';

  @override
  String get decisionTitle => '决策';

  @override
  String get decisionSubtitle => '选择技能，描述请求，获得决策而非生成文本。';

  @override
  String get decisionSkill => '技能';

  @override
  String get decisionInput => '请求文本';

  @override
  String get decisionExample => '使用示例';

  @override
  String get decisionPolicy => '决策策略';

  @override
  String get decisionBalanced => '均衡';

  @override
  String get decisionCareful => '不确定时不作决策';

  @override
  String get decisionBestEffort => '允许不确定的决策';

  @override
  String get decisionRun => '开始决策';

  @override
  String get decisionAccepted => '决策已通过置信度检查';

  @override
  String get decisionAbstained => '置信度不足';

  @override
  String get decisionAbstainBody => '无法给出可靠决策。请明确请求或更换技能。';

  @override
  String get decisionConfidence => '置信度分数';

  @override
  String get decisionTotal => '总耗时';

  @override
  String get decisionResonance => '共振耗时';

  @override
  String get decisionExplain => '为何做出此决策？';

  @override
  String get decisionErrorHelp => '重构误差越小，匹配越好。置信度不等于实测准确率。';

  @override
  String get decisionCopy => '复制 JSON';

  @override
  String get decisionOffline =>
      '本地决策留在手机上。仅确认的预言机请求会向服务商发送文本。可导入 Cortiq 0.8+ 创建的 CMF Decision 文件以添加自定义技能。';

  @override
  String get oracleTitle => '预言机';

  @override
  String get oracleDescription => '可选的 OpenAI 兼容 API，用于本地技能无法可靠决策的情况。每次请求均需确认。';

  @override
  String get oracleEnabled => '启用手动预言机';

  @override
  String get oracleModel => '模型 ID';

  @override
  String get oracleKeyHelp => '密钥保存在设备加密存储中，不会通过手机 API 共享。';

  @override
  String get oracleSave => '保存';

  @override
  String get oracleDelete => '删除密钥并重置';

  @override
  String get oracleAsk => '询问预言机';

  @override
  String get oracleConfirm => '将请求和技能标准发送给所选服务商？可能产生 API 费用。';

  @override
  String get oracleAnswer => '预言机回答';

  @override
  String get oracleNotTraining => '外部回答，非本地决策。不会重新训练模型。';

  @override
  String get oracleManual => '默认关闭 · 每次请求需确认';

  @override
  String get modelKindDecision => '决策';

  @override
  String get modelKindChat => '聊天';

  @override
  String get modelDecisionHelp => '选择选项或不作决策，不生成聊天回复。';

  @override
  String get modelChatHelp => '生成文本并回复消息。';

  @override
  String get modelOpenDecisions => '打开决策';

  @override
  String get skillBanking => '银行业务咨询';

  @override
  String get skillAssistant => '助手请求';

  @override
  String get skillCommands => '设备命令';

  @override
  String get oracleApiUrl => 'API 基础 URL';

  @override
  String get oracleApiKey => 'API 密钥';

  @override
  String get oracleStorageError => '安全存储不可用，请重试。';

  @override
  String get oracleUrlError => '请使用 HTTPS 基础 URL，不含凭据、查询参数或片段。';

  @override
  String get oracleModelError => '请输入模型 ID，不超过 200 个字符。';

  @override
  String get oracleKeyError => '请输入 API 密钥，不要包含空格。';

  @override
  String get oracleRequestError => '无法获取预言机回答，请检查网络连接和 API 设置。';

  @override
  String oracleHttpError(int status) {
    return '服务商返回 HTTP $status。请检查 API 密钥、模型 ID 和账户余额。';
  }

  @override
  String get oracleInvalidResponse => '预言机回答不符合此技能允许的结果，未被接受。';

  @override
  String get decisionFailed => '无法获取本地决策。请确认已加载 CMF Decision 模型和技能。';

  @override
  String get modelKindSkill => '技能扩展';

  @override
  String get modelKindAddon => '附加组件';

  @override
  String get modelSkillHelp => '这是基础聊天模型的扩展，不是独立模型，不能作为聊天或决策模型打开。';

  @override
  String get modelKindSpeech => '语音识别';

  @override
  String get modelSpeechHelp =>
      '在本设备上把语音转成文字。加载模型后，在“聊天”中对着麦克风口述，或转写一个 WAV 文件。';

  @override
  String get chatSpeechHint => '点击麦克风并说话';

  @override
  String get chatRecordStart => '录音';

  @override
  String get chatRecordStop => '停止录音';

  @override
  String chatRecording(String seconds) {
    return '录音中… $seconds 秒';
  }

  @override
  String get chatTranscribing => '正在转写… 可能需要一分钟';

  @override
  String chatVoiceNote(String seconds) {
    return '语音 · $seconds 秒';
  }

  @override
  String get chatMicDenied => '麦克风权限被拒绝。请在系统设置中允许。';

  @override
  String get chatRecordingTooShort => '录音太短。';

  @override
  String get chatAttachAudio => '转写 WAV 文件';

  @override
  String get chatAudioUnreadable => '这不是应用能读取的 WAV 文件。';

  @override
  String statsAudio(String seconds) {
    return '$seconds 秒音频';
  }

  @override
  String statsRecord(String id) {
    return '记录 $id';
  }

  @override
  String get chatReport => '举报这条 AI 回复';

  @override
  String get reportTitle => '举报 AI 回复';

  @override
  String get reportIntro =>
      '这条回复由在您设备上运行的 AI 模型生成。如果它具有冒犯性、危险或其他不当内容，请告诉我们：举报能让我们知道哪些模型有问题，从而在目录中移除或标记它们，并改进过滤。';

  @override
  String get reportReasonSexual => '色情内容';

  @override
  String get reportReasonHateful => '仇恨或歧视';

  @override
  String get reportReasonViolent => '暴力或危险行为';

  @override
  String get reportReasonSelfHarm => '自残或自杀';

  @override
  String get reportReasonHarassment => '辱骂或骚扰';

  @override
  String get reportReasonIllegal => '违法活动';

  @override
  String get reportReasonMisinformation => '虚假或误导性信息';

  @override
  String get reportReasonOther => '其他';

  @override
  String get reportComment => '备注（可选）';

  @override
  String get reportIncludePrompt => '附上我的上一条消息';

  @override
  String get reportDisclosure =>
      '将发送给开发者：这条回复的文本、模型名称、应用版本、您的备注，以及（如勾选）您的上一条消息。不会发送聊天或文件中的其他任何内容。';

  @override
  String get reportSend => '发送';

  @override
  String get reportSent => '谢谢，举报已发送。该回复已隐藏。';

  @override
  String get reportQueued => '举报已保存，联网后将发送。该回复已隐藏。';

  @override
  String get reportedReplyHidden => '您已举报这条回复，它已被隐藏。';

  @override
  String get reportedReplyShow => '显示';

  @override
  String get reportedReplyHide => '隐藏';

  @override
  String get chatReasoning => '推理过程';

  @override
  String get chatThinking => '思考中…';

  @override
  String statsFirstToken(String seconds) {
    return '首个 token $seconds 秒';
  }

  @override
  String get toolNotRun => '模型请求此工具，应用不会执行它。';

  @override
  String get memoryTitle => '模型记忆';

  @override
  String get memoryNote => '表格和答案以明文保存在模型文件中。删除或重新下载模型会将其清除。';

  @override
  String get memoryTables => '表格';

  @override
  String get memoryCards => '精确答案';

  @override
  String get memoryTeach => '教一个表格';

  @override
  String get memoryAddCard => '添加答案';

  @override
  String get memoryCardHint => '当消息与此问题完全一致时，模型会逐字给出此答案。';

  @override
  String get memoryCardQuestion => '问题';

  @override
  String get memoryCardAnswer => '答案';

  @override
  String get memoryLessonQuestion => '关于表格的问题';

  @override
  String get memoryLessonQuestionHint =>
      '请用英语或俄语，例如：Which hall has the most seats?';

  @override
  String get memoryLessonTable => '表格（CSV）';

  @override
  String get memoryLessonTableHint =>
      '表头包含 id 和两列。行名和列名使用拉丁字母，数值为不超过 1,000,000 的整数。';

  @override
  String get memoryNames => '如何称呼';

  @override
  String get memoryNamesHint => '为识别问题，模型需要两种语言的名称。四个名称必须互不相同。';

  @override
  String get memorySwap => '交换两列';

  @override
  String get memoryNameEntity => '一行代表什么';

  @override
  String memoryNameColumn(String column) {
    return '列 $column';
  }

  @override
  String memoryNameMul(String a, String b) {
    return '$a × $b，合计';
  }

  @override
  String get memoryCheck => '检查';

  @override
  String get memoryIsRight => '这个答案正确吗？';

  @override
  String get memoryYes => '正确，记住';

  @override
  String get memoryNo => '不正确';

  @override
  String get memoryReword => '未保存任何内容。请换一种说法并写明列名，然后重新检查。';

  @override
  String memoryNewWords(String words) {
    return '它将理解的新词：$words';
  }

  @override
  String get memoryUnread => '无法读懂该问题。请用简单的话询问某一列，不要附加条件。';

  @override
  String get memorySaved => '已保存到模型文件';

  @override
  String get memoryKnown => '模型已经知道了';

  @override
  String get memoryFailed => '保存失败';

  @override
  String memoryRemoveConfirm(String name) {
    return '要从模型中移除“$name”吗？';
  }

  @override
  String get memoryEraseWarning => '保存在此模型中的表格和答案将一并删除。';

  @override
  String get memoryReplaceTitle => '要替换模型吗？';

  @override
  String memoryReplaceBody(String name) {
    return '设备上已有 $name。新文件不包含您添加的表格和答案。';
  }

  @override
  String get memoryReplace => '替换';

  @override
  String get memoryUnknownTable => '模型没有学过这个表格，答案可能是猜测。';

  @override
  String get memoryTeachThis => '教这个表格';

  @override
  String get memoryPickColumn => '要统计什么？';

  @override
  String get memoryOpSum => '总计';

  @override
  String get memoryOpMax => '最大值';

  @override
  String get memoryOpMin => '最小值';

  @override
  String get memoryOpArgmax => '哪个最多';

  @override
  String get memoryOpArgmin => '哪个最少';

  @override
  String get statsCard => '精确答案';

  @override
  String get statsTable => '根据表格计算';

  @override
  String get statsNoAnswer => '无答案';
}
