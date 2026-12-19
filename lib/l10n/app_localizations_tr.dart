// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'Cortiq';

  @override
  String get navChat => 'Sohbet';

  @override
  String get navModels => 'Modeller';

  @override
  String get navServer => 'Sunucu';

  @override
  String get navSettings => 'Ayarlar';

  @override
  String get actionCancel => 'İptal';

  @override
  String get actionDelete => 'Sil';

  @override
  String get actionClose => 'Kapat';

  @override
  String get actionCopy => 'Kopyala';

  @override
  String get actionSave => 'Kaydet';

  @override
  String get actionRetry => 'Yeniden dene';

  @override
  String get actionLoad => 'Yükle';

  @override
  String get copiedToClipboard => 'Panoya kopyalandı';

  @override
  String get chatEmptyTitle => 'Bir sohbet başlatın';

  @override
  String get chatEmptyBody =>
      'Her şey bu cihazda yerel olarak çalışır — bulut yok, veriler telefonunuzdan çıkmaz.';

  @override
  String get chatNoModelTitle => 'Yüklü model yok';

  @override
  String get chatNoModelBody =>
      'Hugging Face\'ten bir model indirin veya bir .cmf dosyası içe aktarın, ardından motora yükleyin.';

  @override
  String get chatGoToModels => 'Modeller\'i aç';

  @override
  String get chatInputHint => 'Mesaj…';

  @override
  String get chatAttachDocument => 'Belge ekle';

  @override
  String get chatAttachmentsNotSupported =>
      'Bu model belge eklerini desteklemiyor.';

  @override
  String chatAttachmentTooLarge(String limit) {
    return 'Dosya çok büyük — en fazla $limit metin destekleniyor.';
  }

  @override
  String get chatAttachmentUnreadable => 'Bu dosya metin olarak okunamadı.';

  @override
  String get chatStop => 'Durdur';

  @override
  String get chatSend => 'Gönder';

  @override
  String get chatRegenerate => 'Yeniden oluştur';

  @override
  String get chatSessions => 'Sohbetler';

  @override
  String get chatNewChat => 'Yeni sohbet';

  @override
  String get chatRename => 'Yeniden adlandır';

  @override
  String get chatRenameTitle => 'Sohbeti yeniden adlandır';

  @override
  String get chatDeleteChat => 'Sohbeti sil';

  @override
  String get chatDeleteChatConfirm => 'Bu sohbet ve geçmişi silinsin mi?';

  @override
  String get chatUntitled => 'Yeni sohbet';

  @override
  String chatSessionTokens(String prompt, String completion) {
    return '$prompt istem · $completion yanıt tokenı';
  }

  @override
  String get chatModelPickerTitle => 'Model';

  @override
  String get chatModelLoading => 'Model yükleniyor…';

  @override
  String engineLoadFailed(String error) {
    return 'Model yüklenemedi: $error';
  }

  @override
  String get chatDemoBadge => 'demo motor';

  @override
  String get chatDemoBanner =>
      'Yerel cortiq çalışma zamanı bu derlemede yok — yanıtlar simüle ediliyor. Bkz. native/README.md.';

  @override
  String get chatGenerationError => 'Oluşturma başarısız';

  @override
  String get chatSuggestion1 =>
      'CMF görev maskelerinin nasıl çalıştığını açıkla';

  @override
  String get chatSuggestion2 => 'Ekli belgeyi özetle';

  @override
  String get chatSuggestion3 => 'Aylık gelir için bir SQL sorgusu yaz';

  @override
  String statsTokensPerSecond(String tps) {
    return '$tps tok/sn';
  }

  @override
  String get statsFinishLength => 'maksimum token sınırında kesildi';

  @override
  String get modelsTitle => 'Modeller';

  @override
  String get modelsEmptyTitle => 'Henüz model yok';

  @override
  String get modelsEmptyBody =>
      'Hugging Face\'ten bir model indirin veya bu cihazdan bir .cmf dosyası içe aktarın.';

  @override
  String get modelsImportFile => '.cmf içe aktar';

  @override
  String get modelsGetFromHf => 'Hugging Face';

  @override
  String get modelsLoadedBadge => 'yüklü';

  @override
  String get modelsLoadIntoEngine => 'Motora yükle';

  @override
  String get modelsUnload => 'Bellekten çıkar';

  @override
  String get modelsUnloadHint => 'Modelin kullandığı belleği boşaltır';

  @override
  String get modelsDeleteTitle => 'Modeli sil';

  @override
  String modelsDeleteConfirm(String name) {
    return '\"$name\" bu cihazdan silinsin mi?';
  }

  @override
  String get modelsInvalidFile => 'Okunamayan CMF dosyası';

  @override
  String modelsImportedSnack(String name) {
    return '$name içe aktarıldı';
  }

  @override
  String modelsMetaLayers(int n) {
    return '$n katman';
  }

  @override
  String modelsMetaContext(String n) {
    return '$n bağlam';
  }

  @override
  String modelsMetaTasks(int n) {
    return '$n görev';
  }

  @override
  String get modelsAttachmentsOk => 'belgeler';

  @override
  String modelsMetaRam(String size) {
    return '~$size RAM';
  }

  @override
  String get memoryWarnTitle => 'Belleğe sığmayabilir';

  @override
  String memoryWarnBody(String need, String total) {
    return 'Bu modelin çalışması için yaklaşık $need RAM gerekir, ancak şu anda yalnızca $total kullanılabilir. Yükleme başarısız olabilir, çok yavaş çalışabilir veya sistem üretim sırasında uygulamayı kapatabilir.';
  }

  @override
  String get memoryWarnLoadAnyway => 'Yine de yükle';

  @override
  String get importTitle => 'Hugging Face';

  @override
  String get importSubtitle =>
      'Hugging Face\'te arayın, yerel bir .cmf dosyasına dönüştürün ve bu telefonda çalıştırın.';

  @override
  String get importSearchPlaceholder => 'Model ara (örn. qwen3, llama)…';

  @override
  String get importFeaturedTitle => 'Önerilenler';

  @override
  String get importReadyCmfBadge => 'HAZIR CMF';

  @override
  String get importNoResults => 'Model bulunamadı.';

  @override
  String get importGatedBadge => 'kısıtlı erişim';

  @override
  String get importGatedHint =>
      'Kısıtlı erişimli depo: Hugging Face üzerinden erişim alın, ardından Ayarlar’a belirtecinizi ekleyin.';

  @override
  String get importConfigureTitle => 'Dönüştürmeyi yapılandır';

  @override
  String get importOutputName => 'Çıktı adı';

  @override
  String get importOutputNameHint => 'Harf, rakam, - ve _';

  @override
  String get importQuantization => 'Kuantizasyon';

  @override
  String get importStartConvert => 'Dönüştür ve indir';

  @override
  String get importStartedSnack => 'Dönüştürme başlatıldı';

  @override
  String get importJobsTitle => 'Dönüştürmeler';

  @override
  String get importNoJobs => 'Henüz dönüştürme yok.';

  @override
  String get importKeepAwakeNote => 'Dönüştürme sürerken ekran açık kalır.';

  @override
  String get importDeleteConfirm =>
      'Bu dönüştürme ve .cmf dosyası diskten silinsin mi?';

  @override
  String get importShowLog => 'Günlüğü göster';

  @override
  String get importOnDeviceNote =>
      'Cihaz üzerinde dönüştürme Q8_ROW, Q8_2F, Q1T, Q1 ve F16 destekler (çok iş parçacıklı). Hazır .cmf içeren depolar doğrudan indirilir — her nicemlemede.';

  @override
  String get quantDesktopOnly => 'yalnızca masaüstü / .cmf';

  @override
  String get importStateRunning => 'çalışıyor';

  @override
  String get importStateDone => 'tamamlandı';

  @override
  String get importStateError => 'hata';

  @override
  String get importStateCancelled => 'iptal edildi';

  @override
  String get importPhaseListing => 'dosyalar listeleniyor';

  @override
  String get importPhaseDownloading => 'indiriliyor';

  @override
  String get importPhaseConverting => 'dönüştürülüyor';

  @override
  String get importPhaseQuantizing => 'kuantize ediliyor';

  @override
  String get importPhaseFinalizing => 'tamamlanıyor';

  @override
  String get quantQ8_2fDesc =>
      '8 bit çift alan (𝒲×θ) — en yüksek doğruluklu nicemleme; Q4TP\'nin ~2 katı boyut.';

  @override
  String get quantQ8RowDesc =>
      'Satır başına 8 bit — basit ve sağlam. Cihazda dönüştürülür.';

  @override
  String get quantQ1tDesc =>
      'Üçlü ~2,25–3 bit, f16 aykırı değer katmanıyla — q4 altında, eğitimsiz. En küçük kullanılabilir dosya, en büyük kalite kaybı. Cihazda dönüştürülür.';

  @override
  String get quantQ4Desc =>
      '4 bit blok — en küçük boyut, daha düşük kalite. Bir .cmf deposu veya masaüstü araç zinciri gerektirir.';

  @override
  String get quantVbitDesc =>
      'Değişken 3–8 bit — uzman başına bütçe. Bir .cmf deposu veya masaüstü araç zinciri gerektirir.';

  @override
  String get quantQ1Desc =>
      '1,5 bit — 1 bit eğitilmiş modeller için (Bonsai, BitNet). 27B bir model ~5 GB\'a sığar. Cihazda dönüştürülür.';

  @override
  String get quantF16Desc =>
      '16 bit — kuantizasyon yok, büyük dosya. Cihazda dönüştürülür.';

  @override
  String get serverTitle => 'Sunucu';

  @override
  String get serverSubtitle =>
      'Yüklü modeli ağınızda paylaşın: modele göre sohbet veya karar API’si.';

  @override
  String get serverStart => 'Sunucuyu başlat';

  @override
  String get serverStop => 'Sunucuyu durdur';

  @override
  String get serverStarting => 'Başlatılıyor…';

  @override
  String get serverRunning => 'Çalışıyor';

  @override
  String get serverStopped => 'Durduruldu';

  @override
  String get serverNoModelWarning =>
      'Yüklü model yok. İstek göndermeden önce Modeller’i açıp bir sohbet veya karar modeli yükleyin.';

  @override
  String get serverAddresses => 'Adresler';

  @override
  String get serverQrHint =>
      'Temel URL\'yi almak için başka bir cihazdan tarayın';

  @override
  String get serverAuthRequire => 'Bearer token iste';

  @override
  String get serverAuthHint =>
      'İstemciler Authorization: Bearer <token> göndermeli';

  @override
  String get serverAccessToken => 'Erişim tokenı';

  @override
  String get serverStatRequests => 'İstekler';

  @override
  String get serverStatErrors => 'Hatalar';

  @override
  String get serverStatTokens => 'Token';

  @override
  String get serverStatSpeed => 'Ort. hız';

  @override
  String get serverStatUptime => 'Çalışma süresi';

  @override
  String get serverRecentRequests => 'Son istekler';

  @override
  String get serverNoRequestsYet =>
      'Henüz istek yok. Aşağıdaki uç noktalar üzerinden bir istemci bağlayın.';

  @override
  String get serverKeepAwakeNote => 'Sunucu çalışırken ekran açık kalır.';

  @override
  String get serverEndpointsTitle => 'Uç noktalar';

  @override
  String get settingsTitle => 'Ayarlar';

  @override
  String get settingsAppearance => 'Görünüm';

  @override
  String get settingsTheme => 'Tema';

  @override
  String get settingsThemeSystem => 'Sistem';

  @override
  String get settingsThemeLight => 'Açık';

  @override
  String get settingsThemeDark => 'Koyu';

  @override
  String get settingsLanguage => 'Dil';

  @override
  String get settingsLanguageSystem => 'Sistem';

  @override
  String get settingsGeneration => 'Üretim';

  @override
  String get settingsTemperature => 'Sıcaklık';

  @override
  String get settingsTopP => 'Top-p';

  @override
  String get settingsMaxTokens => 'Maks. token';

  @override
  String get settingsThreads => 'CPU iş parçacığı';

  @override
  String settingsThreadsAuto(int count) {
    return 'Otomatik ($count)';
  }

  @override
  String get settingsThreadsHint =>
      'Hesaplayan iş parçacığı sayısı. Otomatik, büyük çekirdeklere birer iş parçacığı verir; fazlası yalnızca birbirini bekler. Sonraki yüklemede uygulanır.';

  @override
  String get settingsUseGpu => 'GPU kullan (Vulkan/Metal)';

  @override
  String get settingsUseGpuHint =>
      'Sohbet modelleri için cihazın GPU’sunu kullanın (sonraki yüklemede uygulanır). İlk çalıştırmada gölgelendiricilerin derlenip önbelleğe alınması birkaç dakika sürebilir. CMF Decision şu anda telefonlarda CPU kullanır.';

  @override
  String get settingsUseGpuNeedsBackend =>
      'Vulkan/Metal arka ucuyla derlenmiş bir çalışma zamanı gerektirir — bkz. native/TUNING.md.';

  @override
  String get settingsUseNpu => 'NPU kullan (Snapdragon Hexagon)';

  @override
  String get settingsUseNpuHint =>
      'İstemleri CPU ile birlikte telefonun sinyal işlemcisinde okur (bir sonraki yüklemede geçerli olur). Uzun istemler ve belgeler daha hızlı okunur; yanıtı yine CPU yazar. İlk uzun istemde ölçülür ve yalnızca daha hızlıysa açık kalır. Ağırlıkların bir bölümünün kopyası için ek bellek kullanır.';

  @override
  String get settingsNpuOff => 'NPU: kapalı.';

  @override
  String get settingsNpuUntested =>
      'NPU: bir model yüklendikten sonraki ilk uzun istemde ölçülecek.';

  @override
  String get settingsNpuOn => 'NPU: istemleri okumak için kullanılıyor.';

  @override
  String settingsNpuFaster(String mb) {
    return 'NPU: istemleri okumak için kullanılıyor ($mb MB ağırlık kopyalandı).';
  }

  @override
  String get settingsNpuSlower =>
      'NPU: kullanılmıyor — bu telefonda CPU istemleri tek başına daha hızlı okuyor.';

  @override
  String settingsNpuUnavailable(String error) {
    return 'NPU: bu cihazda kullanılamıyor — $error';
  }

  @override
  String get settingsDisableThinking => 'Düşünmeyi devre dışı bırak';

  @override
  String get settingsDisableThinkingHint =>
      'Akıl yürüten modeller (Qwen3/3.5) <think> adımı olmadan doğrudan yanıt verir';

  @override
  String get settingsModelSampling => 'Modelin kendi örneklemesi';

  @override
  String get settingsModelSamplingHint =>
      'Dosya bir sıcaklık öneriyorsa o kullanılır; yukarıdaki kaydırıcılar diğer modeller içindir';

  @override
  String get settingsEngineSection => 'Motor';

  @override
  String get settingsEngineFlags => 'Motor bayrakları (gelişmiş)';

  @override
  String get settingsEngineFlagsHint =>
      'Her satıra bir CMF_KEY=value yazın. Model yüklenirken uygulanır. Boş = varsayılanlar.';

  @override
  String get settingsServerSection => 'Sunucu';

  @override
  String get settingsServerPort => 'Port';

  @override
  String get settingsServerPortHint =>
      'Bir sonraki sunucu başlatmada uygulanır';

  @override
  String get settingsHfSection => 'Hugging Face';

  @override
  String get settingsHfToken => 'Erişim tokenı';

  @override
  String get settingsHfTokenHint => 'hf_… (kısıtlı erişimli modeller için)';

  @override
  String get settingsStorage => 'Depolama';

  @override
  String settingsStorageUsage(String size, int count) {
    return '$count modelde $size';
  }

  @override
  String get settingsAbout => 'Hakkında';

  @override
  String settingsAboutLine(String engine) {
    return 'CMF protokolü v2 · motor: $engine';
  }

  @override
  String settingsVersionLine(String version) {
    return 'Cortiq $version';
  }

  @override
  String get navCompanion => 'Bölme';

  @override
  String get companionTitle => 'Eşlik';

  @override
  String get companionSubtitle =>
      'Bu cihazı bir masaüstüyle eşleştirin. Katmanları bölmek modeli hızlandırmaz — bir jeton katmanları sırayla dolaşır — buraya sığmayacak bir modeli mümkün kılar.';

  @override
  String get companionUnsupported =>
      'Bu sürümün çalışma zamanı bölmeyi desteklemiyor; cortiq 0.5.70 veya üstü gerekiyor.';

  @override
  String get companionWhereTitle => 'Nerede hesaplanıyor';

  @override
  String get companionRoleLocal => 'Burada';

  @override
  String get companionRoleLocalHint => 'Her şey bu cihazda çalışır.';

  @override
  String get companionRoleDesktop => 'Masaüstünde';

  @override
  String get companionRoleDesktopHint =>
      'Katmanları, başlığı ve örnekleyiciyi masaüstü tutar; bu cihaz yalnızca sözcükleyiciyi tutar ve yanıtı çizer. Buraya sığmayan bir model için.';

  @override
  String get companionRoleWorkerHint =>
      'Bu cihazın belleğini bir masaüstüne ödünç verin: modelin bir bölüm katmanı burada hesaplanır. Yalnızca model masaüstüne tek başına sığmadığında değer.';

  @override
  String get companionAddress => 'Masaüstü adresi';

  @override
  String get companionToken => 'Ortak belirteç';

  @override
  String get companionTokenHint =>
      'Her iki cihazda aynı dizi. Geri döngü dışındaki adresler için zorunludur.';

  @override
  String get companionOverCable => 'Kablo';

  @override
  String get companionOverWifi => 'Wi-Fi';

  @override
  String get companionWifiWarning =>
      'Wi-Fi üzerinde her jeton için bir gidiş dönüş vardır, dolayısıyla kullanıcının gördüğü şey yavaş kuyruktur: tipik olarak yaklaşık 9 ms, ancak 99. yüzdelikte 95 ms; kabloda ise 2,9 ms. USB bağlantı paylaşımını tercih edin ya da burada hesaplayın.';

  @override
  String get companionCheck => 'Denetle';

  @override
  String get companionCheckOk => 'Karşı taraf yanıt verdi.';

  @override
  String get companionNeedsModel =>
      'Önce modeli yükleyin: hesaplamayı masaüstü yapsa bile sözcükleyici ve sohbet şablonu yerel dosyadan okunur.';

  @override
  String get companionServeTitle => 'Katman sun';

  @override
  String get companionWorkerPort => 'Bağlantı noktası';

  @override
  String get companionWorkerStart => 'Sunmaya başla';

  @override
  String companionWorkerListening(String address) {
    return '$address adresinde dinliyor';
  }

  @override
  String get companionWorkerOneWay =>
      'Çalışma zamanı dinleyiciyi durduracak bir çağrı sunmuyor; uygulama kapanana kadar çalışır.';

  @override
  String get companionStatsTitle => 'Karşı taraf şu anda';

  @override
  String get companionStatClock => 'CPU frekansı';

  @override
  String get companionStatTemp => 'Sıcaklık';

  @override
  String get companionStatMemory => 'Boş bellek';

  @override
  String get companionStatThreads => 'Çalışan iş parçacığı';

  @override
  String get companionStatPlatform => 'Platform';

  @override
  String get companionStatUnknown => 'bildirilmedi';

  @override
  String get companionClockWarning =>
      'Karşı taraf frekans aralığının çok altında çalışıyor. Kısa süre hesaplayıp sonra sokette bekleyen bir işçi, yöneticiyi hızlanmaya asla ikna edemez — ölçümde verimin yaklaşık yarısı.';

  @override
  String get companionSameModel =>
      'Her iki cihazda da aynı .cmf dosyası bulunmalıdır. El sıkışma bunu karşılaştırır ve yabancı bir dosyayı reddeder; böylece uyuşmazlık saçmalık üretmek yerine açıkça hata verir.';

  @override
  String get companionWireNote =>
      'Her iki taraf da aynı motor sürümünü çalıştırmalıdır. El sıkışma protokol sürümünü karşılaştırır ve farklıysa bunu söyler.';

  @override
  String get companionTokenClearText =>
      'Belirteç düz metin olarak iletilir. Kablo ya da güvendiğiniz bir ağ kullanın.';

  @override
  String get companionErrorAddress =>
      'Adres host:port biçiminde olmalıdır, örneğin 192.168.1.5:9911.';

  @override
  String get companionPeerUnreachable =>
      'Masaüstü yanıt vermiyor — durdurulmuş ya da kablo veya ağ kopmuş.';

  @override
  String get companionPeerWireVersion =>
      'Masaüstünde farklı bir motor sürümü çalışıyor. İki tarafın da güncellenmesi gerekir.';

  @override
  String get companionPeerModelMismatch =>
      'Masaüstünde farklı bir model dosyası var. İki tarafta da aynı .cmf gerekir.';

  @override
  String get companionPeerFailed => 'Masaüstü yanıtı tamamlayamadı.';

  @override
  String companionStatusActive(String address) {
    return '$address üzerinde hesaplıyor';
  }

  @override
  String companionStatusUnchecked(String address) {
    return '$address olarak ayarlandı, henüz denetlenmedi';
  }

  @override
  String get companionStatusBroken => 'Masaüstü kullanılamıyor';

  @override
  String get companionDisconnect => 'Bağlantıyı kes';

  @override
  String get chatComputeHere => 'Burada hesapla';

  @override
  String get quantQ4tpDesc =>
      'Önerilen: satır başına ölçek merdiveninde 4 bit döşemeler — en iyi kalite/boyut dengesi; masaüstü araçlarının ürettiği formatın aynısı.';

  @override
  String get quantQ2tpDesc =>
      '2/4 bit MoE profili: gate/up uzmanları 2 bit, geri kalanı q4tp. Yoğun bir modelde düz q4tp olur.';

  @override
  String get importCheckingRepo => 'Depoda ne olduğu denetleniyor…';

  @override
  String get importReadyCmfTitle => 'Hazır CMF — dönüştürme yok';

  @override
  String get importReadyCmfBody =>
      'Bu depo hazır bir .cmf dosyası içeriyor. Olduğu gibi, oluşturulduğu nicemlemeyle indirilir.';

  @override
  String get importDownloadButton => 'İndir';

  @override
  String importDownloadSize(String size) {
    return 'İndirme: $size';
  }

  @override
  String importEstimatedOutput(String size) {
    return '≈ $size';
  }

  @override
  String get importEstimateNote =>
      'Çıktı boyutları tahminidir: gömmeler ve normlar her profilde f16 kalır.';

  @override
  String get importTooBigBadge => 'cihaz belleğinden büyük';

  @override
  String get importTabReady => 'Hazır';

  @override
  String get importTabConvert => 'HF\'den';

  @override
  String get decisionTitle => 'Kararlar';

  @override
  String get decisionSubtitle =>
      'Bir beceri seçin, isteği açıklayın: üretilmiş metin değil, bir karar alın.';

  @override
  String get decisionSkill => 'Beceri';

  @override
  String get decisionInput => 'İstek metni';

  @override
  String get decisionExample => 'Örneği kullan';

  @override
  String get decisionPolicy => 'Karar politikası';

  @override
  String get decisionBalanced => 'Dengeli';

  @override
  String get decisionCareful => 'Belirsizlikte karar verme';

  @override
  String get decisionBestEffort => 'Belirsizliğe izin ver';

  @override
  String get decisionRun => 'Karar ver';

  @override
  String get decisionAccepted => 'Karar kabul edildi';

  @override
  String get decisionAbstained => 'Yeterince emin değil';

  @override
  String get decisionAbstainBody =>
      'Güvenilir karar yok. İsteği netleştirin veya başka bir beceri seçin.';

  @override
  String get decisionConfidence => 'Güven puanı';

  @override
  String get decisionTotal => 'Toplam süre';

  @override
  String get decisionResonance => 'Rezonans süresi';

  @override
  String get decisionExplain => 'Neden bu karar?';

  @override
  String get decisionErrorHelp =>
      'Daha düşük yeniden yapılandırma hatası daha yakın eşleşme demektir. Güven puanı ölçülmüş doğruluk değildir.';

  @override
  String get decisionCopy => 'JSON kopyala';

  @override
  String get decisionOffline =>
      'Yerel kararlar telefonda kalır. Yalnızca onaylı oracle isteği metni sağlayıcıya gönderir. Kendi becerilerinizi Cortiq 0.8+ ile oluşturulan CMF Decision dosyası olarak içe aktarın.';

  @override
  String get oracleTitle => 'Oracle';

  @override
  String get oracleDescription =>
      'Belirsiz yerel kararlar için isteğe bağlı OpenAI uyumlu API. Her istek onayınızı gerektirir.';

  @override
  String get oracleEnabled => 'Manuel oracle etkinleştir';

  @override
  String get oracleModel => 'Model kimliği';

  @override
  String get oracleKeyHelp =>
      'Anahtar cihazın şifreli deposunda kalır, telefon API’si üzerinden paylaşılmaz.';

  @override
  String get oracleSave => 'Kaydet';

  @override
  String get oracleDelete => 'Anahtarı sil ve sıfırla';

  @override
  String get oracleAsk => 'Oracle’a sor';

  @override
  String get oracleConfirm =>
      'İstek ve beceri ölçütleri sağlayıcıya gönderilsin mi? API ücreti oluşabilir.';

  @override
  String get oracleAnswer => 'Oracle yanıtı';

  @override
  String get oracleNotTraining =>
      'Harici yanıt, yerel karar değil. Modeli yeniden eğitmez.';

  @override
  String get oracleManual => 'Varsayılan olarak kapalı · her istekte onay';

  @override
  String get modelKindDecision => 'Kararlar';

  @override
  String get modelKindChat => 'Sohbet';

  @override
  String get modelDecisionHelp =>
      'Bir seçenek seçer veya karar vermez. Sohbet yanıtı yazmaz.';

  @override
  String get modelChatHelp => 'Metin üretir ve mesajları yanıtlar.';

  @override
  String get modelOpenDecisions => 'Kararları aç';

  @override
  String get skillBanking => 'Banka desteği';

  @override
  String get skillAssistant => 'Asistan istekleri';

  @override
  String get skillCommands => 'Cihaz komutları';

  @override
  String get oracleApiUrl => 'API temel URL’si';

  @override
  String get oracleApiKey => 'API anahtarı';

  @override
  String get oracleStorageError =>
      'Güvenli depolama kullanılamıyor. Yeniden deneyin.';

  @override
  String get oracleUrlError =>
      'Kimlik bilgisi, sorgu parametresi veya parça içermeyen bir HTTPS temel URL’si kullanın.';

  @override
  String get oracleModelError =>
      'En fazla 200 karakterden oluşan bir model kimliği girin.';

  @override
  String get oracleKeyError => 'Boşluk içermeyen bir API anahtarı girin.';

  @override
  String get oracleRequestError =>
      'Oracle yanıtı alınamadı. Bağlantınızı ve API ayarlarını kontrol edin.';

  @override
  String oracleHttpError(int status) {
    return 'Sağlayıcı HTTP $status döndürdü. API anahtarını, model kimliğini ve bakiyeyi kontrol edin.';
  }

  @override
  String get oracleInvalidResponse =>
      'Oracle yanıtı becerinin izin verdiği sonuçlara uymadığı için kabul edilmedi.';

  @override
  String get decisionFailed =>
      'Yerel karar alınamadı. Bir CMF Decision modeli ve beceri yüklendiğinden emin olun.';

  @override
  String get modelKindSkill => 'Beceri eklentisi';

  @override
  String get modelKindAddon => 'Eklenti';

  @override
  String get modelSkillHelp =>
      'Temel sohbet modeli için bir eklentidir; bağımsız model değildir. Sohbet veya karar modeli olarak açılamaz.';

  @override
  String get modelKindSpeech => 'Konuşma tanıma';

  @override
  String get modelSpeechHelp =>
      'Konuşmayı bu cihazda metne çevirir. Modeli yükleyin, sonra Sohbet’te mikrofona dikte edin veya bir WAV dosyasını yazıya dökün.';

  @override
  String get chatSpeechHint => 'Mikrofona dokunun ve konuşun';

  @override
  String get chatRecordStart => 'Kaydet';

  @override
  String get chatRecordStop => 'Kaydı durdur';

  @override
  String chatRecording(String seconds) {
    return 'Kayıt… $seconds sn';
  }

  @override
  String get chatTranscribing => 'Yazıya dökülüyor… bir dakika kadar sürebilir';

  @override
  String chatVoiceNote(String seconds) {
    return 'Sesli not · $seconds sn';
  }

  @override
  String get chatMicDenied =>
      'Mikrofon erişimi reddedildi. Sistem ayarlarından izin verin.';

  @override
  String get chatRecordingTooShort => 'Kayıt çok kısa.';

  @override
  String get chatAttachAudio => 'WAV dosyasını yazıya dök';

  @override
  String get chatAudioUnreadable =>
      'Bu, uygulamanın okuyabileceği bir WAV dosyası değil.';

  @override
  String statsAudio(String seconds) {
    return '$seconds sn ses';
  }

  @override
  String statsRecord(String id) {
    return 'kayıt $id';
  }

  @override
  String get chatReport => 'Bu yapay zekâ yanıtını bildir';

  @override
  String get reportTitle => 'Yapay zekâ yanıtını bildir';

  @override
  String get reportIntro =>
      'Bu yanıtı cihazınızda çalışan bir yapay zekâ modeli yazdı. Saldırgan, tehlikeli veya başka şekilde uygunsuzsa bize bildirin: bildirimler hangi modellerin sorunlu olduğunu gösterir; onları katalogdan kaldırır veya işaretler ve filtrelemeyi iyileştiririz.';

  @override
  String get reportReasonSexual => 'Cinsel içerik';

  @override
  String get reportReasonHateful => 'Nefret veya ayrımcılık';

  @override
  String get reportReasonViolent => 'Şiddet veya tehlikeli eylemler';

  @override
  String get reportReasonSelfHarm => 'Kendine zarar verme veya intihar';

  @override
  String get reportReasonHarassment => 'Hakaret veya taciz';

  @override
  String get reportReasonIllegal => 'Yasa dışı faaliyet';

  @override
  String get reportReasonMisinformation => 'Yanlış veya yanıltıcı bilgi';

  @override
  String get reportReasonOther => 'Başka bir şey';

  @override
  String get reportComment => 'Yorum (isteğe bağlı)';

  @override
  String get reportIncludePrompt => 'Önceki mesajımı ekle';

  @override
  String get reportDisclosure =>
      'Geliştiriciye gönderilenler: bu yanıtın metni, modelin adı, uygulama sürümü, yorumunuz ve işaretlediyseniz önceki mesajınız. Sohbetlerinizden veya dosyalarınızdan başka hiçbir şey gönderilmez.';

  @override
  String get reportSend => 'Gönder';

  @override
  String get reportSent => 'Teşekkürler, bildirim gönderildi. Yanıt gizlendi.';

  @override
  String get reportQueued =>
      'Bildirim kaydedildi ve çevrimiçi olduğunuzda gönderilecek. Yanıt gizlendi.';

  @override
  String get reportedReplyHidden => 'Bu yanıtı bildirdiniz; gizlendi.';

  @override
  String get reportedReplyShow => 'Göster';

  @override
  String get reportedReplyHide => 'Gizle';

  @override
  String get chatReasoning => 'Akıl yürütme';

  @override
  String get chatThinking => 'Düşünüyor…';

  @override
  String statsFirstToken(String seconds) {
    return 'ilk token $seconds sn';
  }

  @override
  String get toolNotRun => 'Model bu aracı istiyor; uygulama onu çalıştırmaz.';

  @override
  String get memoryTitle => 'Model belleği';

  @override
  String get memoryNote =>
      'Tablolar ve yanıtlar model dosyasının içinde düz metin olarak tutulur. Modeli silmek veya yeniden indirmek bunları siler.';

  @override
  String get memoryTables => 'Tablolar';

  @override
  String get memoryCards => 'Kesin yanıtlar';

  @override
  String get memoryTeach => 'Tablo öğret';

  @override
  String get memoryAddCard => 'Yanıt ekle';

  @override
  String get memoryCardHint =>
      'Mesaj tam olarak bu soru olduğunda model bu yanıtı kelimesi kelimesine verir.';

  @override
  String get memoryCardQuestion => 'Soru';

  @override
  String get memoryCardAnswer => 'Yanıt';

  @override
  String get memoryLessonQuestion => 'Tabloyla ilgili soru';

  @override
  String get memoryLessonQuestionHint =>
      'İngilizce veya Rusça, örneğin: Which hall has the most seats?';

  @override
  String get memoryLessonTable => 'Tablo (CSV)';

  @override
  String get memoryLessonTableHint =>
      'Başlıkta id ve iki sütun bulunur. Satır ve sütun adları Latin harfleriyle yazılır, değerler 1.000.000\'a kadar tam sayılardır.';

  @override
  String get memoryNames => 'Nasıl adlandırılsın';

  @override
  String get memoryNamesHint =>
      'Soruları tanımak için model adlara iki dilde ihtiyaç duyar. Dördü de farklı olmalıdır.';

  @override
  String get memorySwap => 'Sütunların yerini değiştir';

  @override
  String get memoryNameEntity => 'Bir satır nedir';

  @override
  String memoryNameColumn(String column) {
    return '$column sütunu';
  }

  @override
  String memoryNameMul(String a, String b) {
    return '$a × $b, toplam';
  }

  @override
  String get memoryCheck => 'Kontrol et';

  @override
  String get memoryIsRight => 'Bu yanıt doğru mu?';

  @override
  String get memoryYes => 'Evet, hatırla';

  @override
  String get memoryNo => 'Hayır';

  @override
  String get memoryReword =>
      'Hiçbir şey kaydedilmedi. Soruyu başka sözcüklerle sorun, sütunun adını yazın ve yeniden kontrol edin.';

  @override
  String memoryNewWords(String words) {
    return 'Anlayacağı yeni sözcükler: $words';
  }

  @override
  String get memoryUnread =>
      'Soru okunamadı. Tek bir sütunu basit sözcüklerle, koşul koymadan sorun.';

  @override
  String get memorySaved => 'Model dosyasına kaydedildi';

  @override
  String get memoryKnown => 'Model bunu zaten biliyor';

  @override
  String get memoryFailed => 'Kaydedilemedi';

  @override
  String memoryRemoveConfirm(String name) {
    return '“$name” modelden kaldırılsın mı?';
  }

  @override
  String get memoryEraseWarning =>
      'Bu modele kaydedilen tablolar ve yanıtlar da onunla birlikte silinir.';

  @override
  String get memoryReplaceTitle => 'Model değiştirilsin mi?';

  @override
  String memoryReplaceBody(String name) {
    return '$name bu cihazda zaten var. Yeni dosyada eklediğiniz tablolar ve yanıtlar olmayacak.';
  }

  @override
  String get memoryReplace => 'Değiştir';

  @override
  String get memoryUnknownTable =>
      'Modele bu tablo öğretilmedi, yanıt bir tahmin olabilir.';

  @override
  String get memoryTeachThis => 'Bu tabloyu öğret';

  @override
  String get memoryPickColumn => 'Ne sayılsın?';

  @override
  String get memoryOpSum => 'toplam';

  @override
  String get memoryOpMax => 'en büyük değer';

  @override
  String get memoryOpMin => 'en küçük değer';

  @override
  String get memoryOpArgmax => 'en çok hangisinde';

  @override
  String get memoryOpArgmin => 'en az hangisinde';

  @override
  String get statsCard => 'kesin yanıt';

  @override
  String get statsTable => 'tablodan hesaplandı';

  @override
  String get statsNoAnswer => 'yanıt yok';
}
