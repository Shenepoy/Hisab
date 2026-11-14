/// Pure GitHub release selection for FOSS and test APK updates.
library;

import '../build_env.dart';
import 'app_update_models.dart';

const String hisabGithubOwner = 'Zyzto';
const String hisabGithubRepo = 'Hisab';

final _semver = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?$');
final _sha256Line = RegExp(r'^([a-fA-F0-9]{64})\s+\*?(.+)$', multiLine: true);

class SemVer {
  const SemVer(this.major, this.minor, this.patch, [this.pre]);

  final int major;
  final int minor;
  final int patch;
  final String? pre;

  String get core => '$major.$minor.$patch';

  int compareCore(SemVer other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  static SemVer? tryParse(String raw) {
    final match = _semver.firstMatch(raw.trim());
    if (match == null) return null;
    return SemVer(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      match.group(4),
    );
  }
}

class GithubAsset {
  const GithubAsset({
    required this.name,
    required this.downloadUrl,
    this.sizeBytes,
  });

  final String name;
  final String downloadUrl;
  final int? sizeBytes;
}

class GithubRelease {
  const GithubRelease({
    required this.tag,
    required this.prerelease,
    this.body,
    this.assets = const [],
  });

  final String tag;
  final bool prerelease;
  final String? body;
  final List<GithubAsset> assets;

  factory GithubRelease.fromJson(Map<String, dynamic> json) {
    final rawAssets = json['assets'];
    return GithubRelease(
      tag: (json['tag_name'] as String? ?? '').trim(),
      prerelease: json['prerelease'] == true,
      body: json['body'] as String?,
      assets: [
        if (rawAssets is List)
          for (final asset in rawAssets)
            if (asset is Map<String, dynamic> &&
                (asset['name'] as String?) != null &&
                (asset['browser_download_url'] as String?) != null)
              GithubAsset(
                name: asset['name'] as String,
                downloadUrl: asset['browser_download_url'] as String,
                sizeBytes: asset['size'] is int ? asset['size'] as int : null,
              ),
      ],
    );
  }
}

class UpdateMetadata {
  const UpdateMetadata({
    this.version,
    this.versionCode,
    this.checksums = const {},
  });

  final String? version;
  final int? versionCode;
  final Map<String, String> checksums;
}

bool isTestReleaseTag(String tag) {
  final parsed = SemVer.tryParse(tag);
  return parsed?.pre == 'test';
}

bool isStableReleaseTag(String tag) {
  final parsed = SemVer.tryParse(tag);
  return parsed != null && (parsed.pre == null || parsed.pre!.isEmpty);
}

String apkAssetName({required HisabDistribution channel, required String abi}) {
  switch (channel) {
    case HisabDistribution.foss:
      return 'app-$abi-foss-release.apk';
    case HisabDistribution.test:
      return 'cloud-$abi-debug.apk';
    case HisabDistribution.cloud:
      return 'cloud-$abi-release.apk';
  }
}

GithubAsset? selectAbiAsset({
  required Iterable<GithubAsset> assets,
  required HisabDistribution channel,
  required List<String> supportedAbis,
}) {
  for (final abi in supportedAbis) {
    final wanted = apkAssetName(channel: channel, abi: abi);
    for (final asset in assets) {
      if (asset.name == wanted) return asset;
    }
  }
  return null;
}

GithubRelease? selectChannelRelease({
  required Iterable<GithubRelease> releases,
  required HisabDistribution channel,
}) {
  final candidates = releases.where((release) {
    switch (channel) {
      case HisabDistribution.foss:
        return !release.prerelease && isStableReleaseTag(release.tag);
      case HisabDistribution.test:
        return isTestReleaseTag(release.tag);
      case HisabDistribution.cloud:
        return false;
    }
  }).toList();
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) {
    final av = SemVer.tryParse(a.tag);
    final bv = SemVer.tryParse(b.tag);
    if (av == null || bv == null) return b.tag.compareTo(a.tag);
    return bv.compareCore(av);
  });
  return candidates.first;
}

bool isNewerRelease({
  required String remoteVersion,
  required String installedVersion,
  int? remoteBuild,
  required int installedBuild,
}) {
  final remote = SemVer.tryParse(remoteVersion);
  final installed = SemVer.tryParse(installedVersion);
  if (remote == null || installed == null) return false;
  final core = remote.compareCore(installed);
  if (core != 0) return core > 0;
  if (remoteBuild == null) return false;
  return remoteBuild > installedBuild;
}

Map<String, String> parseSha256Sums(String body) {
  final sums = <String, String>{};
  for (final match in _sha256Line.allMatches(body)) {
    final name = match.group(2)!.trim().split(RegExp(r'[/\\]')).last;
    sums[name] = match.group(1)!.toLowerCase();
  }
  return sums;
}

UpdateMetadata parseUpdateJson(Map<String, dynamic> json) {
  final rawSums = json['checksums'] ?? json['sha256'];
  final checksums = <String, String>{};
  if (rawSums is Map) {
    rawSums.forEach((key, value) {
      if (key is String && value is String && value.length == 64) {
        checksums[key] = value.toLowerCase();
      }
    });
  }
  return UpdateMetadata(
    version: json['version'] as String?,
    versionCode: json['versionCode'] is int
        ? json['versionCode'] as int
        : int.tryParse('${json['versionCode'] ?? ''}'),
    checksums: checksums,
  );
}

AppUpdateOffer? offerFromRelease({
  required GithubRelease release,
  required HisabDistribution channel,
  required List<String> supportedAbis,
  required String installedVersion,
  required int installedBuild,
  UpdateMetadata? metadata,
}) {
  final asset = selectAbiAsset(
    assets: release.assets,
    channel: channel,
    supportedAbis: supportedAbis,
  );
  if (asset == null) return null;
  final parsed = SemVer.tryParse(release.tag);
  final version = metadata?.version ?? parsed?.core;
  if (version == null) return null;
  final versionCode = metadata?.versionCode;
  if (!isNewerRelease(
    remoteVersion: version,
    installedVersion: installedVersion,
    remoteBuild: versionCode,
    installedBuild: installedBuild,
  )) {
    return null;
  }
  return AppUpdateOffer(
    kind: AppUpdateKind.githubApk,
    version: version,
    versionCode: versionCode,
    releaseNotes: release.body?.trim().isEmpty == true ? null : release.body,
    downloadUrl: asset.downloadUrl,
    sha256: metadata?.checksums[asset.name],
    assetName: asset.name,
    sizeBytes: asset.sizeBytes,
  );
}

GithubAsset? checksumAsset(Iterable<GithubAsset> assets) {
  for (final name in const ['SHA256SUMS', 'SHA256SUMS.txt', 'checksums.txt']) {
    for (final asset in assets) {
      if (asset.name == name) return asset;
    }
  }
  return null;
}

GithubAsset? updateJsonAsset(Iterable<GithubAsset> assets) {
  for (final asset in assets) {
    if (asset.name == 'update.json') return asset;
  }
  return null;
}

class ApkUpdateCacheRecord {
  const ApkUpdateCacheRecord({
    required this.version,
    this.versionCode,
    this.sha256,
    this.downloadUrl,
    this.sizeBytes,
  });

  final String version;
  final int? versionCode;
  final String? sha256;
  final String? downloadUrl;
  final int? sizeBytes;

  factory ApkUpdateCacheRecord.fromOffer(
    AppUpdateOffer offer, {
    required int sizeBytes,
  }) {
    return ApkUpdateCacheRecord(
      version: offer.version,
      versionCode: offer.versionCode,
      sha256: offer.sha256?.toLowerCase(),
      downloadUrl: offer.downloadUrl,
      sizeBytes: sizeBytes,
    );
  }

  factory ApkUpdateCacheRecord.fromJson(Map<String, dynamic> json) {
    return ApkUpdateCacheRecord(
      version: json['version'] as String? ?? '',
      versionCode: json['versionCode'] is int
          ? json['versionCode'] as int
          : int.tryParse('${json['versionCode'] ?? ''}'),
      sha256: (json['sha256'] as String?)?.toLowerCase(),
      downloadUrl: json['downloadUrl'] as String?,
      sizeBytes: json['sizeBytes'] is int
          ? json['sizeBytes'] as int
          : int.tryParse('${json['sizeBytes'] ?? ''}'),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'version': version,
      if (versionCode != null) 'versionCode': versionCode,
      if (sha256 != null) 'sha256': sha256,
      if (downloadUrl != null) 'downloadUrl': downloadUrl,
      if (sizeBytes != null) 'sizeBytes': sizeBytes,
    };
  }

  bool matches(AppUpdateOffer offer) {
    if (offer.kind != AppUpdateKind.githubApk) return false;
    final offerSha = offer.sha256?.toLowerCase();
    if (sha256 != null &&
        sha256!.isNotEmpty &&
        offerSha != null &&
        offerSha.isNotEmpty) {
      return sha256 == offerSha;
    }
    if (version != offer.version) return false;
    if (versionCode != null &&
        offer.versionCode != null &&
        versionCode != offer.versionCode) {
      return false;
    }
    if (downloadUrl != null &&
        offer.downloadUrl != null &&
        downloadUrl != offer.downloadUrl) {
      return false;
    }
    return true;
  }
}
