import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:hisab/core/update/apk_installer.dart';
import 'package:hisab/core/update/app_update_controller.dart';
import 'package:hisab/core/update/app_update_models.dart';
import 'package:hisab/core/update/app_update_providers.dart';
import 'package:package_info_plus/package_info_plus.dart';

class _FakeSource implements AppUpdateSource {
  _FakeSource({this.offer, this.startError});

  AppUpdateOffer? offer;
  Object? startError;
  int checkCount = 0;

  @override
  Future<AppUpdateOffer?> check({
    required String installedVersion,
    required int installedBuild,
    required String installedPackage,
    required List<String> supportedAbis,
  }) async {
    checkCount += 1;
    return offer;
  }

  @override
  Future<void> start(
    AppUpdateOffer offer, {
    required void Function(AppUpdateState state) emit,
    required AppUpdateState current,
    required String installedPackage,
  }) async {
    if (startError != null) throw startError!;
    emit(
      current.copyWith(
        phase: AppUpdatePhase.readyToInstall,
        offer: offer,
        localApkPath: '/tmp/update.apk',
        progress: 1,
      ),
    );
  }

  @override
  Future<void> complete(AppUpdateState current) async {}

  @override
  Future<String?> readyApkPath(AppUpdateOffer offer) async => null;

  @override
  Future<void> discardCached() async {}
}

class _AllowedInstaller extends ApkInstaller {
  @override
  Future<bool> canRequestPackageInstalls() async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(apkInstallChannelName), (
          call,
        ) async {
          if (call.method == 'supportedAbis') {
            return <String>['arm64-v8a'];
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(apkInstallChannelName),
          null,
        );
  });

  Future<PackageInfo> packageInfo() async {
    return PackageInfo(
      appName: 'Hisab',
      packageName: 'com.shenepoy.hisab',
      version: '1.2.3',
      buildNumber: '10',
    );
  }

  (AppUpdateController, ProviderContainer) mount(
    AppUpdateController controller,
  ) {
    final container = ProviderContainer(
      overrides: [appUpdateControllerProvider.overrideWith(() => controller)],
    );
    addTearDown(container.dispose);
    container.read(appUpdateControllerProvider);
    return (container.read(appUpdateControllerProvider.notifier), container);
  }

  test('moves from checking to available or idle', () async {
    final source = _FakeSource(
      offer: const AppUpdateOffer(
        kind: AppUpdateKind.githubApk,
        version: '1.2.4',
      ),
    );
    final (controller, container) = mount(
      AppUpdateController(source: source, packageInfo: packageInfo),
    );
    await controller.check();
    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.available,
    );
    expect(
      container.read(appUpdateControllerProvider).showAppBarAction,
      isTrue,
    );

    source.offer = null;
    await controller.check();
    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.idle,
    );
    expect(
      container.read(appUpdateControllerProvider).showAppBarAction,
      isFalse,
    );
  });

  test('records source errors', () async {
    final source = _FakeSource()..offer = null;
    final (controller, container) = mount(
      AppUpdateController(source: _ThrowingSource(), packageInfo: packageInfo),
    );
    await controller.check();
    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.error,
    );
    expect(
      container.read(appUpdateControllerProvider).errorMessage,
      'could_not_check_for_updates',
    );
    expect(source.checkCount, 0);
  });

  test('starts and completes an available update', () async {
    final source = _FakeSource(
      offer: const AppUpdateOffer(
        kind: AppUpdateKind.githubApk,
        version: '1.2.4',
      ),
    );
    final (controller, container) = mount(
      AppUpdateController(
        source: source,
        installer: _AllowedInstaller(),
        packageInfo: packageInfo,
      ),
    );
    await controller.check();
    await controller.startUpdate();
    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.readyToInstall,
    );
    await controller.completeInstall();
    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.readyToInstall,
    );
  });

  test('maps checksum failures to a verify error', () async {
    final source = _FakeSource(
      offer: const AppUpdateOffer(
        kind: AppUpdateKind.githubApk,
        version: '1.2.4',
      ),
      startError: StateError('checksum_mismatch'),
    );
    final (controller, container) = mount(
      AppUpdateController(source: source, packageInfo: packageInfo),
    );
    await controller.check();
    await controller.startUpdate();
    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.error,
    );
    expect(
      container.read(appUpdateControllerProvider).errorMessage,
      'update_verify_failed',
    );
  });

  test('maps install permission failures', () async {
    final source = _FakeSource(
      offer: const AppUpdateOffer(
        kind: AppUpdateKind.githubApk,
        version: '1.2.4',
      ),
      startError: StateError('install_permission_required'),
    );
    final (controller, container) = mount(
      AppUpdateController(source: source, packageInfo: packageInfo),
    );
    await controller.check();
    await controller.startUpdate();
    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.error,
    );
    expect(
      container.read(appUpdateControllerProvider).errorMessage,
      'update_permission_required',
    );
  });
}

class _ThrowingSource implements AppUpdateSource {
  @override
  Future<AppUpdateOffer?> check({
    required String installedVersion,
    required int installedBuild,
    required String installedPackage,
    required List<String> supportedAbis,
  }) async {
    throw StateError('network');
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
