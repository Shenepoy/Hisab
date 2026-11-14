/// Production store updates via Play flexible flow and iOS StoreKit.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:in_app_update_flutter/in_app_update_flutter.dart';
import 'package:upgrader/upgrader.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:version/version.dart';

import '../build_env.dart';
import 'app_update_models.dart';

AppUpdateSource createPlayStoreUpdateSource({Upgrader? upgrader}) {
  return StoreUpdateSource(upgrader: upgrader);
}

class StoreUpdateSource implements AppUpdateSource {
  StoreUpdateSource({
    InAppUpdateFlutter? plugin,
    Upgrader? upgrader,
    Uri? playListingUri,
  }) : _plugin = plugin ?? InAppUpdateFlutter(),
       _upgrader = upgrader,
       playListingUri =
           playListingUri ??
           Uri.https('play.google.com', '/store/apps/details', {
             'id': 'com.shenepoy.hisab',
           });

  final InAppUpdateFlutter _plugin;
  final Upgrader? _upgrader;
  final Uri playListingUri;
  StreamSubscription<InstallStateAndroid>? _installSub;

  @override
  Future<AppUpdateOffer?> check({
    required String installedVersion,
    required int installedBuild,
    required String installedPackage,
    required List<String> supportedAbis,
  }) async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _checkAndroid();
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _checkIos(installedVersion);
    }
    return null;
  }

  Future<AppUpdateOffer?> _checkAndroid() async {
    try {
      final info = await _plugin.checkUpdateAndroid();
      if (info.updateAvailability !=
          UpdateAvailabilityAndroid.updateAvailable) {
        return null;
      }
      return AppUpdateOffer(
        kind: AppUpdateKind.playFlexible,
        version: '${info.availableVersionCode ?? ''}',
        versionCode: info.availableVersionCode,
      );
    } catch (e) {
      Log.debug('Play update check failed', error: e);
      return null;
    }
  }

  Future<AppUpdateOffer?> _checkIos(String installedVersion) async {
    if (hisabAppStoreId.isEmpty) return null;
    final upgrader = _upgrader;
    if (upgrader == null) return null;
    await upgrader.updateVersionInfo();
    final store = upgrader.versionInfo?.appStoreVersion;
    if (store == null) return null;
    try {
      if (store <= Version.parse(installedVersion)) return null;
    } catch (e) {
      Log.debug('iOS store version parse failed', error: e);
      return null;
    }
    return AppUpdateOffer(
      kind: AppUpdateKind.iosStore,
      version: store.toString(),
    );
  }

  @override
  Future<void> start(
    AppUpdateOffer offer, {
    required void Function(AppUpdateState state) emit,
    required AppUpdateState current,
    required String installedPackage,
  }) async {
    if (offer.kind == AppUpdateKind.iosStore) {
      if (hisabAppStoreId.isEmpty) {
        emit(
          current.copyWith(
            phase: AppUpdatePhase.error,
            errorMessage: 'could_not_check_for_updates',
          ),
        );
        return;
      }
      await _plugin.showUpdateForIos(appStoreId: hisabAppStoreId);
      return;
    }
    try {
      emit(
        current.copyWith(
          phase: AppUpdatePhase.downloading,
          offer: offer,
          progress: 0,
          clearError: true,
        ),
      );
      await _installSub?.cancel();
      _installSub = _plugin.installStateStreamAndroid.listen((state) {
        if (state.status == InstallStatusAndroid.downloaded) {
          emit(
            current.copyWith(
              phase: AppUpdatePhase.readyToInstall,
              offer: offer,
              progress: 1,
              clearError: true,
            ),
          );
          return;
        }
        if (state.status == InstallStatusAndroid.downloading) {
          emit(
            current.copyWith(
              phase: AppUpdatePhase.downloading,
              offer: offer,
              progress: _progress(state),
              clearError: true,
            ),
          );
        }
      });
      await _plugin.startFlexibleUpdateAndroid();
    } catch (e) {
      Log.debug('Flexible Play update failed; opening listing', error: e);
      await _openPlayListing();
      emit(
        current.copyWith(
          phase: AppUpdatePhase.error,
          errorMessage: 'update_failed',
        ),
      );
    }
  }

  @override
  Future<void> complete(AppUpdateState current) async {
    if (current.offer?.kind != AppUpdateKind.playFlexible) return;
    await _plugin.completeUpdateAndroid();
  }

  @override
  Future<String?> readyApkPath(AppUpdateOffer offer) async => null;

  @override
  Future<void> discardCached() async {}

  double? _progress(InstallStateAndroid state) {
    final total = state.totalBytesToDownload;
    if (total <= 0) return null;
    return (state.bytesDownloaded / total).clamp(0, 1);
  }

  Future<void> _openPlayListing() async {
    try {
      await launchUrl(playListingUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      Log.debug('Opening Play listing failed', error: e);
    }
  }
}
