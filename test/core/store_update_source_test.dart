import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/update/app_update_models.dart';
import 'package:hisab/core/update/store_update_source.dart';
import 'package:in_app_update_flutter/in_app_update_flutter.dart';

class _FakePlugin extends InAppUpdateFlutter {
  bool available = true;
  Object? checkError;
  Object? startError;
  int flexibleStarts = 0;
  int completes = 0;
  int iosShows = 0;
  final StreamController<InstallStateAndroid> states =
      StreamController<InstallStateAndroid>.broadcast();

  @override
  Future<AppUpdateInfoAndroid> checkUpdateAndroid() async {
    if (checkError != null) throw checkError!;
    return AppUpdateInfoAndroid(
      updateAvailability: available
          ? UpdateAvailabilityAndroid.updateAvailable
          : UpdateAvailabilityAndroid.updateNotAvailable,
      availableVersionCode: 42,
      updatePriority: 1,
      isImmediateUpdateAllowed: true,
      isFlexibleUpdateAllowed: true,
      installStatus: InstallStatusAndroid.unknown,
    );
  }

  @override
  Future<UpdateResultAndroid> startFlexibleUpdateAndroid({
    bool allowAssetPackDeletion = false,
  }) async {
    if (startError != null) throw startError!;
    flexibleStarts += 1;
    states.add(
      const InstallStateAndroid(
        status: InstallStatusAndroid.downloaded,
        bytesDownloaded: 10,
        totalBytesToDownload: 10,
      ),
    );
    return UpdateResultAndroid.success;
  }

  @override
  Stream<InstallStateAndroid> get installStateStreamAndroid => states.stream;

  @override
  Future<void> completeUpdateAndroid() async {
    completes += 1;
  }

  @override
  Future<void> showUpdateForIos({required String appStoreId}) async {
    iosShows += 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  Future<AppUpdateOffer?> checkWith(_FakePlugin plugin) {
    return StoreUpdateSource(plugin: plugin).check(
      installedVersion: '1.0.0',
      installedBuild: 1,
      installedPackage: 'com.shenepoy.hisab',
      supportedAbis: const ['arm64-v8a'],
    );
  }

  test('Android reports a flexible offer when Play has an update', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final offer = await checkWith(_FakePlugin());
    expect(offer?.kind, AppUpdateKind.playFlexible);
    expect(offer?.versionCode, 42);
  });

  test('Android hides the action when Play has no update', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final offer = await checkWith(_FakePlugin()..available = false);
    expect(offer, isNull);
  });

  test('Android plugin errors do not surface an offer', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final offer = await checkWith(
      _FakePlugin()..checkError = StateError('play'),
    );
    expect(offer, isNull);
  });

  test('iOS checking stays dormant without an App Store ID', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final offer = await checkWith(_FakePlugin());
    expect(offer, isNull);
  });

  test('starts the flexible Play flow and marks it ready', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final plugin = _FakePlugin();
    final source = StoreUpdateSource(plugin: plugin);
    final states = <AppUpdateState>[];
    const offer = AppUpdateOffer(
      kind: AppUpdateKind.playFlexible,
      version: '42',
    );
    await source.start(
      offer,
      emit: states.add,
      current: const AppUpdateState(
        phase: AppUpdatePhase.available,
        offer: offer,
      ),
      installedPackage: 'com.shenepoy.hisab',
    );
    await Future<void>.delayed(Duration.zero);
    expect(plugin.flexibleStarts, 1);
    expect(states.last.phase, AppUpdatePhase.readyToInstall);
  });

  test('Play start failures emit an error after listing fallback', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final plugin = _FakePlugin()..startError = StateError('plugin');
    final source = StoreUpdateSource(plugin: plugin);
    final states = <AppUpdateState>[];
    const offer = AppUpdateOffer(
      kind: AppUpdateKind.playFlexible,
      version: '42',
    );
    await source.start(
      offer,
      emit: states.add,
      current: const AppUpdateState(
        phase: AppUpdatePhase.available,
        offer: offer,
      ),
      installedPackage: 'com.shenepoy.hisab',
    );
    expect(states.last.phase, AppUpdatePhase.error);
    expect(states.last.errorMessage, 'update_failed');
  });

  test('iOS start fails cleanly while the listing ID is empty', () async {
    final plugin = _FakePlugin();
    final source = StoreUpdateSource(plugin: plugin);
    final states = <AppUpdateState>[];
    const offer = AppUpdateOffer(
      kind: AppUpdateKind.iosStore,
      version: '2.0.0',
    );
    await source.start(
      offer,
      emit: states.add,
      current: const AppUpdateState(
        phase: AppUpdatePhase.available,
        offer: offer,
      ),
      installedPackage: 'com.shenepoy.hisab',
    );
    expect(plugin.iosShows, 0);
    expect(states.single.phase, AppUpdatePhase.error);
    expect(states.single.errorMessage, 'could_not_check_for_updates');
  });

  test('complete only finishes a Play flexible update', () async {
    final plugin = _FakePlugin();
    final source = StoreUpdateSource(plugin: plugin);
    await source.complete(
      const AppUpdateState(
        phase: AppUpdatePhase.readyToInstall,
        offer: AppUpdateOffer(kind: AppUpdateKind.githubApk, version: '1.2.4'),
      ),
    );
    expect(plugin.completes, 0);
    await source.complete(
      const AppUpdateState(
        phase: AppUpdatePhase.readyToInstall,
        offer: AppUpdateOffer(kind: AppUpdateKind.playFlexible, version: '42'),
      ),
    );
    expect(plugin.completes, 1);
  });
}
