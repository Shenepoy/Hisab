import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/build_env.dart';
import 'package:hisab/core/update/apk_installer.dart';
import 'package:hisab/core/update/app_update_models.dart';
import 'package:hisab/core/update/github_apk_update_source.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _SilentInstaller extends ApkInstaller {
  int verifyCount = 0;
  int installCount = 0;
  bool canInstall = true;

  @override
  Future<List<String>> supportedAbis() async => const ['arm64-v8a'];

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<ApkVerification> verifyApk({
    required String path,
    required String expectedPackage,
  }) async {
    verifyCount += 1;
    return ApkVerification(packageName: expectedPackage, versionCode: 12);
  }

  @override
  Future<void> installApk(String path) async {
    installCount += 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory cacheDir;
  const bytes = [1, 2, 3, 4, 5];
  final digest = sha256.convert(bytes).toString();

  AppUpdateOffer offerFor(String url) {
    return AppUpdateOffer(
      kind: AppUpdateKind.githubApk,
      version: '1.2.4',
      sha256: digest,
      downloadUrl: url,
      sizeBytes: bytes.length,
    );
  }

  setUp(() async {
    cacheDir = await Directory.systemTemp.createTemp('hisab_apk_cache');
  });

  tearDown(() async {
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  test('reuses a verified APK instead of downloading again', () async {
    final apk = File('${cacheDir.path}/update.apk');
    await apk.writeAsBytes(bytes);
    var downloads = 0;
    final source = GithubApkUpdateSource(
      channel: HisabDistribution.foss,
      installer: _SilentInstaller(),
      cacheDirectory: () async => cacheDir,
      client: MockClient((request) async {
        downloads += 1;
        fail('download should not run for a reusable APK: ${request.url}');
      }),
    );

    final states = <AppUpdateState>[];
    await source.start(
      offerFor('https://example.test/update.apk'),
      emit: states.add,
      current: const AppUpdateState(),
      installedPackage: 'com.shenepoy.hisab',
    );

    expect(downloads, 0);
    expect(states.last.phase, AppUpdatePhase.readyToInstall);
    expect(states.last.localApkPath, apk.path);
    expect(await File('${cacheDir.path}/update.json').exists(), isTrue);
    expect(
      await source.readyApkPath(offerFor('https://example.test/update.apk')),
      apk.path,
    );
  });

  test('readyApkPath ignores a cache for a different update', () async {
    final apk = File('${cacheDir.path}/update.apk');
    await apk.writeAsBytes(bytes);
    final source = GithubApkUpdateSource(
      channel: HisabDistribution.foss,
      installer: _SilentInstaller(),
      cacheDirectory: () async => cacheDir,
      client: MockClient((request) async => http.Response('', 404)),
    );
    await source.start(
      offerFor('https://example.test/update.apk'),
      emit: (_) {},
      current: const AppUpdateState(),
      installedPackage: 'com.shenepoy.hisab',
    );

    expect(
      await source.readyApkPath(
        const AppUpdateOffer(
          kind: AppUpdateKind.githubApk,
          version: '1.2.5',
          sha256: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        ),
      ),
      isNull,
    );
  });
}
