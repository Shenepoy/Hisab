/// Downloads and verifies GitHub release APKs for FOSS and test builds.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../build_env.dart';
import 'apk_installer.dart';
import 'app_update_models.dart';
import 'github_release_logic.dart';

class GithubApkUpdateSource implements AppUpdateSource {
  GithubApkUpdateSource({
    http.Client? client,
    ApkInstaller? installer,
    this.owner = hisabGithubOwner,
    this.repo = hisabGithubRepo,
    HisabDistribution? channel,
    Future<Directory> Function()? cacheDirectory,
  }) : _client = client ?? http.Client(),
       _installer = installer ?? ApkInstaller(),
       _cacheDirectory = cacheDirectory,
       channel = channel ?? hisabDistribution;

  final http.Client _client;
  final ApkInstaller _installer;
  final Future<Directory> Function()? _cacheDirectory;
  final String owner;
  final String repo;
  final HisabDistribution channel;

  Uri get _releasesUri => Uri.https(
    'api.github.com',
    '/repos/$owner/$repo/releases',
    {'per_page': '30'},
  );

  Map<String, String> get _headers => const {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'Hisab',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  @override
  Future<AppUpdateOffer?> check({
    required String installedVersion,
    required int installedBuild,
    required String installedPackage,
    required List<String> supportedAbis,
  }) async {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        (channel != HisabDistribution.foss &&
            channel != HisabDistribution.test)) {
      return null;
    }
    final releases = await _listReleases();
    final release = selectChannelRelease(releases: releases, channel: channel);
    if (release == null) return null;
    final metadata = await _loadMetadata(release);
    return offerFromRelease(
      release: release,
      channel: channel,
      supportedAbis: supportedAbis,
      installedVersion: installedVersion,
      installedBuild: installedBuild,
      metadata: metadata,
    );
  }

  @override
  Future<void> start(
    AppUpdateOffer offer, {
    required void Function(AppUpdateState state) emit,
    required AppUpdateState current,
    required String installedPackage,
  }) async {
    final url = offer.downloadUrl;
    if (url == null || url.isEmpty) {
      emit(
        current.copyWith(
          phase: AppUpdatePhase.error,
          errorMessage: 'could_not_check_for_updates',
        ),
      );
      return;
    }
    final reusable = await _reusableFile(offer, current.localApkPath);
    if (reusable != null) {
      await _finishVerified(
        offer: offer,
        file: reusable,
        emit: emit,
        current: current,
        installedPackage: installedPackage,
      );
      return;
    }
    await discardCached();
    emit(
      current.copyWith(
        phase: AppUpdatePhase.downloading,
        offer: offer,
        progress: 0,
        clearError: true,
        clearPath: true,
      ),
    );
    final file = await _downloadApk(
      url: url,
      expectedSize: offer.sizeBytes,
      onProgress: (progress) {
        emit(
          current.copyWith(
            phase: AppUpdatePhase.downloading,
            offer: offer,
            progress: progress,
            clearError: true,
          ),
        );
      },
    );
    await _finishVerified(
      offer: offer,
      file: file,
      emit: emit,
      current: current,
      installedPackage: installedPackage,
    );
  }

  @override
  Future<void> complete(AppUpdateState current) async {
    final path = current.localApkPath;
    if (path == null || !await File(path).exists()) {
      throw StateError('No verified APK ready to install');
    }
    if (!await _installer.canRequestPackageInstalls()) {
      throw StateError('install_permission_required');
    }
    await _installer.installApk(path);
  }

  @override
  Future<String?> readyApkPath(AppUpdateOffer offer) async {
    final dir = await _dir();
    final apk = File(p.join(dir.path, 'update.apk'));
    final meta = File(p.join(dir.path, 'update.json'));
    if (!await apk.exists() || !await meta.exists()) return null;
    try {
      final decoded = jsonDecode(await meta.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final record = ApkUpdateCacheRecord.fromJson(decoded);
      if (!record.matches(offer)) return null;
      final length = await apk.length();
      if (length <= 0) return null;
      if (record.sizeBytes != null && length != record.sizeBytes) return null;
      return apk.path;
    } catch (e) {
      Log.debug('Could not read cached APK metadata', error: e);
      return null;
    }
  }

  @override
  Future<void> discardCached() async {
    final dir = await _dir();
    for (final name in const ['update.apk', 'update.json']) {
      final file = File(p.join(dir.path, name));
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (e) {
          Log.debug('Could not delete cached update file', error: e);
        }
      }
    }
  }

  Future<List<GithubRelease>> _listReleases() async {
    final response = await _client.get(_releasesUri, headers: _headers);
    if (response.statusCode != 200) {
      throw StateError('GitHub releases HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw StateError('GitHub releases payload was not a list');
    }
    return [
      for (final item in decoded)
        if (item is Map<String, dynamic>) GithubRelease.fromJson(item),
    ];
  }

  Future<UpdateMetadata?> _loadMetadata(GithubRelease release) async {
    Map<String, String> checksums = const {};
    final sumsAsset = checksumAsset(release.assets);
    if (sumsAsset != null) {
      try {
        final body = await _getText(sumsAsset.downloadUrl);
        checksums = parseSha256Sums(body);
      } catch (e) {
        Log.debug('Could not read SHA256SUMS', error: e);
      }
    }
    final jsonAsset = updateJsonAsset(release.assets);
    if (jsonAsset == null) {
      return checksums.isEmpty ? null : UpdateMetadata(checksums: checksums);
    }
    try {
      final decoded = jsonDecode(await _getText(jsonAsset.downloadUrl));
      if (decoded is! Map<String, dynamic>) {
        return UpdateMetadata(checksums: checksums);
      }
      final parsed = parseUpdateJson(decoded);
      return UpdateMetadata(
        version: parsed.version,
        versionCode: parsed.versionCode,
        checksums: {...checksums, ...parsed.checksums},
      );
    } catch (e) {
      Log.debug('Could not read update.json', error: e);
      return checksums.isEmpty ? null : UpdateMetadata(checksums: checksums);
    }
  }

  Future<String> _getText(String url) async {
    final response = await _client.get(Uri.parse(url), headers: _headers);
    if (response.statusCode != 200) {
      throw StateError('Asset HTTP ${response.statusCode}');
    }
    return response.body;
  }

  Future<File> _downloadApk({
    required String url,
    required void Function(double progress) onProgress,
    int? expectedSize,
  }) async {
    final request = http.Request('GET', Uri.parse(url));
    request.headers.addAll(_headers);
    final response = await _client.send(request);
    if (response.statusCode != 200) {
      throw StateError('APK download HTTP ${response.statusCode}');
    }
    final dir = await _dir();
    final file = File(p.join(dir.path, 'update.apk'));
    if (await file.exists()) await file.delete();
    final sink = file.openWrite();
    var received = 0;
    final total = expectedSize ?? response.contentLength ?? 0;
    try {
      await for (final chunk in response.stream) {
        received += chunk.length;
        sink.add(chunk);
        if (total > 0) {
          onProgress((received / total).clamp(0, 1));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return file;
  }

  Future<void> _finishVerified({
    required AppUpdateOffer offer,
    required File file,
    required void Function(AppUpdateState state) emit,
    required AppUpdateState current,
    required String installedPackage,
  }) async {
    emit(
      current.copyWith(
        phase: AppUpdatePhase.verifying,
        offer: offer,
        localApkPath: file.path,
        progress: 1,
        clearError: true,
      ),
    );
    try {
      await _verifyFileHash(file, offer.sha256);
      await _installer.verifyApk(
        path: file.path,
        expectedPackage: installedPackage,
      );
      await _writeSidecar(offer, file);
    } catch (_) {
      await discardCached();
      rethrow;
    }
    emit(
      current.copyWith(
        phase: AppUpdatePhase.readyToInstall,
        offer: offer,
        localApkPath: file.path,
        progress: 1,
        clearError: true,
      ),
    );
  }

  Future<File?> _reusableFile(AppUpdateOffer offer, String? hintedPath) async {
    final candidates = <String>[];
    void add(String? path) {
      if (path == null || path.isEmpty || candidates.contains(path)) return;
      candidates.add(path);
    }

    add(hintedPath);
    add(await readyApkPath(offer));
    final fallback = File(p.join((await _dir()).path, 'update.apk'));
    add(fallback.path);
    for (final path in candidates) {
      final file = File(path);
      if (!await file.exists()) continue;
      try {
        await _verifyFileHash(file, offer.sha256);
        return file;
      } catch (_) {
        // Incomplete or stale file; try the next candidate.
      }
    }
    return null;
  }

  Future<void> _writeSidecar(AppUpdateOffer offer, File file) async {
    final record = ApkUpdateCacheRecord.fromOffer(
      offer,
      sizeBytes: await file.length(),
    );
    final meta = File(p.join((await _dir()).path, 'update.json'));
    await meta.writeAsString(jsonEncode(record.toJson()));
  }

  Future<Directory> _dir() async {
    if (_cacheDirectory != null) {
      final dir = await _cacheDirectory!();
      await dir.create(recursive: true);
      return dir;
    }
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'apk_updates'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> _verifyFileHash(File file, String? expected) async {
    if (expected == null || expected.isEmpty) {
      throw StateError('missing_checksum');
    }
    final digest = await sha256.bind(file.openRead()).first;
    final actual = digest.toString();
    if (actual != expected.toLowerCase()) {
      throw StateError('checksum_mismatch');
    }
  }
}
