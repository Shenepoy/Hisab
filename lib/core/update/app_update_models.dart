/// In-app update state shared by FOSS, test, and cloud channels.
library;

enum AppUpdatePhase {
  idle,
  checking,
  available,
  downloading,
  verifying,
  readyToInstall,
  awaitingPermission,
  installing,
  error,
}

enum AppUpdateKind { githubApk, playFlexible, iosStore }

class AppUpdateOffer {
  const AppUpdateOffer({
    required this.kind,
    required this.version,
    this.versionCode,
    this.releaseNotes,
    this.downloadUrl,
    this.sha256,
    this.assetName,
    this.sizeBytes,
  });

  final AppUpdateKind kind;
  final String version;
  final int? versionCode;
  final String? releaseNotes;
  final String? downloadUrl;
  final String? sha256;
  final String? assetName;
  final int? sizeBytes;

  bool get isSideload => kind == AppUpdateKind.githubApk;

  bool isSameUpdate(AppUpdateOffer other) {
    if (kind != other.kind) return false;
    final localSha = sha256?.toLowerCase();
    final otherSha = other.sha256?.toLowerCase();
    if (localSha != null &&
        localSha.isNotEmpty &&
        otherSha != null &&
        otherSha.isNotEmpty) {
      return localSha == otherSha;
    }
    if (versionCode != null && other.versionCode != null) {
      return version == other.version && versionCode == other.versionCode;
    }
    return version == other.version && downloadUrl == other.downloadUrl;
  }
}

class AppUpdateState {
  const AppUpdateState({
    this.phase = AppUpdatePhase.idle,
    this.offer,
    this.progress,
    this.errorMessage,
    this.localApkPath,
  });

  const AppUpdateState.idle() : this();

  final AppUpdatePhase phase;
  final AppUpdateOffer? offer;
  final double? progress;
  final String? errorMessage;
  final String? localApkPath;

  bool get isTransferring =>
      phase == AppUpdatePhase.downloading ||
      phase == AppUpdatePhase.verifying ||
      phase == AppUpdatePhase.installing;

  bool get hasKeptApk =>
      localApkPath != null &&
      (phase == AppUpdatePhase.readyToInstall ||
          phase == AppUpdatePhase.awaitingPermission ||
          phase == AppUpdatePhase.installing ||
          phase == AppUpdatePhase.error);

  bool get showAppBarAction =>
      phase == AppUpdatePhase.available ||
      phase == AppUpdatePhase.downloading ||
      phase == AppUpdatePhase.verifying ||
      phase == AppUpdatePhase.readyToInstall ||
      phase == AppUpdatePhase.awaitingPermission ||
      phase == AppUpdatePhase.installing;

  AppUpdateState copyWith({
    AppUpdatePhase? phase,
    AppUpdateOffer? offer,
    double? progress,
    String? errorMessage,
    String? localApkPath,
    bool clearOffer = false,
    bool clearError = false,
    bool clearProgress = false,
    bool clearPath = false,
  }) {
    return AppUpdateState(
      phase: phase ?? this.phase,
      offer: clearOffer ? null : (offer ?? this.offer),
      progress: clearProgress ? null : (progress ?? this.progress),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      localApkPath: clearPath ? null : (localApkPath ?? this.localApkPath),
    );
  }
}

abstract class AppUpdateSource {
  Future<AppUpdateOffer?> check({
    required String installedVersion,
    required int installedBuild,
    required String installedPackage,
    required List<String> supportedAbis,
  });

  Future<void> start(
    AppUpdateOffer offer, {
    required void Function(AppUpdateState state) emit,
    required AppUpdateState current,
    required String installedPackage,
  });

  Future<void> complete(AppUpdateState current) async {}

  Future<String?> readyApkPath(AppUpdateOffer offer) async => null;

  Future<void> discardCached() async {}
}

class NoopUpdateSource implements AppUpdateSource {
  const NoopUpdateSource();

  @override
  Future<AppUpdateOffer?> check({
    required String installedVersion,
    required int installedBuild,
    required String installedPackage,
    required List<String> supportedAbis,
  }) async {
    return null;
  }

  @override
  Future<void> start(
    AppUpdateOffer offer, {
    required void Function(AppUpdateState state) emit,
    required AppUpdateState current,
    required String installedPackage,
  }) async {}

  @override
  Future<void> complete(AppUpdateState current) async {}

  @override
  Future<String?> readyApkPath(AppUpdateOffer offer) async => null;

  @override
  Future<void> discardCached() async {}
}
