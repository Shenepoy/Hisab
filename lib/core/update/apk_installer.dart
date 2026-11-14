/// Method-channel adapter for verified sideload APK installation.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const apkInstallChannelName = 'hisab/apk_install';

class ApkVerification {
  const ApkVerification({
    required this.packageName,
    required this.versionCode,
    this.versionName,
  });

  final String packageName;
  final int versionCode;
  final String? versionName;

  factory ApkVerification.fromMap(Map<dynamic, dynamic> map) {
    return ApkVerification(
      packageName: map['packageName'] as String? ?? '',
      versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
      versionName: map['versionName'] as String?,
    );
  }
}

class ApkInstaller {
  ApkInstaller({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(apkInstallChannelName);

  final MethodChannel _channel;

  Future<List<String>> supportedAbis() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const [];
    }
    final raw = await _channel.invokeMethod<List<dynamic>>('supportedAbis');
    return [
      for (final abi in raw ?? const [])
        if (abi is String && abi.isNotEmpty) abi,
    ];
  }

  Future<bool> canRequestPackageInstalls() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ??
        false;
  }

  Future<void> openInstallPermissionSettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await _channel.invokeMethod<void>('openInstallPermissionSettings');
  }

  Future<ApkVerification> verifyApk({
    required String path,
    required String expectedPackage,
  }) async {
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'verifyApk',
      {'path': path, 'expectedPackage': expectedPackage},
    );
    if (raw == null) {
      throw StateError('APK verification returned no result');
    }
    return ApkVerification.fromMap(raw);
  }

  Future<void> installApk(String path) async {
    await _channel.invokeMethod<void>('installApk', {'path': path});
  }
}
