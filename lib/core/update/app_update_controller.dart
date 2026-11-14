/// Coordinates update checks, downloads, and installer handoff.
library;

import 'dart:async';

import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'apk_installer.dart';
import 'app_update_models.dart';

class AppUpdateController extends Notifier<AppUpdateState> {
  AppUpdateController({
    required AppUpdateSource source,
    ApkInstaller? installer,
    Future<PackageInfo> Function()? packageInfo,
    bool autoCheck = false,
  }) : _source = source,
       _installer = installer ?? ApkInstaller(),
       _packageInfo = packageInfo ?? PackageInfo.fromPlatform,
       _autoCheck = autoCheck;

  final AppUpdateSource _source;
  final ApkInstaller _installer;
  final Future<PackageInfo> Function() _packageInfo;
  final bool _autoCheck;
  bool _checkInFlight = false;
  bool _startInFlight = false;
  bool _completeInFlight = false;
  bool _debugSeeded = false;

  @override
  AppUpdateState build() {
    if (_autoCheck) {
      // check() reads state; it cannot run while this build is still
      // initializing the provider.
      Future<void>.microtask(check);
    }
    return const AppUpdateState.idle();
  }

  Future<void> check({bool manual = false}) async {
    if (_checkInFlight || _startInFlight || _completeInFlight) return;
    if (state.isTransferring) return;
    final previous = state;
    if (!manual &&
        _debugSeeded &&
        previous.hasKeptApk &&
        previous.offer != null &&
        previous.localApkPath != null) {
      _emit(await _stateForKeptApk(previous.offer!, previous.localApkPath!));
      return;
    }
    _checkInFlight = true;
    final keepChrome = previous.showAppBarAction || previous.hasKeptApk;
    if (!keepChrome) {
      _emit(
        previous.copyWith(phase: AppUpdatePhase.checking, clearError: true),
      );
    }
    try {
      final info = await _packageInfo();
      final abis = await _installer.supportedAbis();
      final offer = await _source.check(
        installedVersion: info.version,
        installedBuild: int.tryParse(info.buildNumber) ?? 0,
        installedPackage: info.packageName,
        supportedAbis: abis,
      );
      if (offer == null) {
        _debugSeeded = false;
        await _source.discardCached();
        _emit(const AppUpdateState.idle());
        return;
      }

      if (previous.offer != null &&
          previous.offer!.isSameUpdate(offer) &&
          previous.localApkPath != null &&
          previous.hasKeptApk) {
        _emit(await _stateForKeptApk(offer, previous.localApkPath!));
        return;
      }

      final cachedPath = await _source.readyApkPath(offer);
      if (cachedPath != null) {
        _emit(await _stateForKeptApk(offer, cachedPath));
        return;
      }

      if (previous.localApkPath != null &&
          (previous.offer == null || !previous.offer!.isSameUpdate(offer))) {
        await _source.discardCached();
      }
      _emit(AppUpdateState(phase: AppUpdatePhase.available, offer: offer));
    } catch (e, st) {
      Log.debug('Update check failed', error: e, stackTrace: st);
      if (previous.hasKeptApk) {
        return;
      }
      _emit(
        previous.copyWith(
          phase: AppUpdatePhase.error,
          errorMessage: 'could_not_check_for_updates',
          clearOffer: !keepChrome,
        ),
      );
    } finally {
      _checkInFlight = false;
    }
  }

  Future<void> startUpdate() async {
    final offer = state.offer;
    if (offer == null || _startInFlight || _completeInFlight) return;
    if (state.isTransferring) return;
    if (state.hasKeptApk &&
        state.offer != null &&
        state.offer!.isSameUpdate(offer)) {
      return;
    }
    _startInFlight = true;
    try {
      final info = await _packageInfo();
      await _source.start(
        offer,
        emit: _emit,
        current: state,
        installedPackage: info.packageName,
      );
    } catch (e, st) {
      Log.debug('Update start failed', error: e, stackTrace: st);
      if (_isVerifyFailure(e)) {
        await _source.discardCached();
      }
      _emit(
        state.copyWith(
          phase: AppUpdatePhase.error,
          errorMessage: _errorKey(e),
          clearPath: _isVerifyFailure(e),
        ),
      );
    } finally {
      _startInFlight = false;
    }
  }

  Future<void> completeInstall() async {
    if (state.phase != AppUpdatePhase.readyToInstall &&
        state.phase != AppUpdatePhase.awaitingPermission) {
      return;
    }
    if (_completeInFlight || _startInFlight) return;
    _completeInFlight = true;
    try {
      if (state.offer?.isSideload == true &&
          !await _installer.canRequestPackageInstalls()) {
        await _installer.openInstallPermissionSettings();
        _emit(
          state.copyWith(
            phase: AppUpdatePhase.awaitingPermission,
            errorMessage: 'update_permission_required',
          ),
        );
        return;
      }
      _emit(state.copyWith(phase: AppUpdatePhase.installing, clearError: true));
      await _source.complete(state);
      _emit(state.copyWith(phase: AppUpdatePhase.readyToInstall));
    } catch (e, st) {
      Log.debug('Update install failed', error: e, stackTrace: st);
      if (_isPermission(e)) {
        await _installer.openInstallPermissionSettings();
        _emit(
          state.copyWith(
            phase: AppUpdatePhase.awaitingPermission,
            errorMessage: 'update_permission_required',
          ),
        );
        return;
      }
      if (_isMissingApk(e)) {
        _debugSeeded = false;
        await _source.discardCached();
        _emit(
          state.copyWith(
            phase: AppUpdatePhase.available,
            errorMessage: 'update_failed',
            clearPath: true,
          ),
        );
        return;
      }
      _emit(
        state.copyWith(
          phase: AppUpdatePhase.readyToInstall,
          errorMessage: _errorKey(e),
        ),
      );
    } finally {
      _completeInFlight = false;
    }
  }

  Future<void> debugSeedKeptApk() async {
    _debugSeeded = true;
    const offer = AppUpdateOffer(
      kind: AppUpdateKind.githubApk,
      version: '9.9.9-debug',
      versionCode: 999,
      releaseNotes: 'Debug-seeded update. The APK path is fake; use this to test the app-bar action and install-permission keep flow.',
    );
    _emit(await _stateForKeptApk(offer, '/tmp/hisab-debug-update.apk'));
  }

  Future<void> onAppResumed() async {
    if (_startInFlight || _completeInFlight || state.isTransferring) return;
    final waitingForPermission = _isWaitingForPermission(state);
    await check();
    if (waitingForPermission &&
        state.phase == AppUpdatePhase.readyToInstall &&
        !_completeInFlight &&
        !_startInFlight) {
      await completeInstall();
    }
  }

  Future<AppUpdateState> _stateForKeptApk(
    AppUpdateOffer offer,
    String path,
  ) async {
    final needsPermission =
        offer.isSideload && !await _installer.canRequestPackageInstalls();
    return AppUpdateState(
      phase: needsPermission
          ? AppUpdatePhase.awaitingPermission
          : AppUpdatePhase.readyToInstall,
      offer: offer,
      localApkPath: path,
      progress: 1,
      errorMessage: needsPermission ? 'update_permission_required' : null,
    );
  }

  bool _isWaitingForPermission(AppUpdateState current) {
    if (current.localApkPath == null) return false;
    if (current.phase == AppUpdatePhase.awaitingPermission) return true;
    return current.phase == AppUpdatePhase.error &&
        current.errorMessage == 'update_permission_required';
  }

  String _errorKey(Object error) {
    final text = error.toString();
    if (_isPermission(error)) {
      return 'update_permission_required';
    }
    if (_isVerifyFailure(error)) {
      return 'update_verify_failed';
    }
    if (text.contains('apk_missing')) {
      return 'update_failed';
    }
    return 'update_failed';
  }

  bool _isPermission(Object error) {
    return error.toString().contains('install_permission_required');
  }

  bool _isVerifyFailure(Object error) {
    final text = error.toString();
    return text.contains('checksum_mismatch') ||
        text.contains('missing_checksum');
  }

  bool _isMissingApk(Object error) {
    final text = error.toString();
    return text.contains('apk_missing') ||
        text.contains('No verified APK ready to install');
  }

  void _emit(AppUpdateState next) {
    state = next;
  }
}
