import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/build_env.dart';
import 'package:hisab/core/update/app_update_models.dart';
import 'package:hisab/core/update/github_release_logic.dart';

GithubRelease _release({
  required String tag,
  bool prerelease = false,
  List<String> assets = const [],
}) {
  return GithubRelease(
    tag: tag,
    prerelease: prerelease,
    body: 'notes for $tag',
    assets: [
      for (final name in assets)
        GithubAsset(
          name: name,
          downloadUrl: 'https://example.test/$name',
          sizeBytes: 10,
        ),
    ],
  );
}

void main() {
  test('parses stable and test tags', () {
    expect(isStableReleaseTag('v1.2.3'), isTrue);
    expect(isTestReleaseTag('v1.2.3-test'), isTrue);
    expect(isStableReleaseTag('v1.2.3-test'), isFalse);
    expect(SemVer.tryParse('v1.2.3')?.core, '1.2.3');
  });

  test('selects the newest matching channel release', () {
    final releases = [
      _release(tag: 'v1.2.3', assets: ['app-arm64-v8a-foss-release.apk']),
      _release(
        tag: 'v1.2.4-test',
        prerelease: true,
        assets: ['cloud-arm64-v8a-debug.apk'],
      ),
      _release(tag: 'v1.2.2', assets: ['app-arm64-v8a-foss-release.apk']),
    ];

    expect(
      selectChannelRelease(
        releases: releases,
        channel: HisabDistribution.foss,
      )?.tag,
      'v1.2.3',
    );
    expect(
      selectChannelRelease(
        releases: releases,
        channel: HisabDistribution.test,
      )?.tag,
      'v1.2.4-test',
    );
    expect(
      selectChannelRelease(
        releases: releases,
        channel: HisabDistribution.cloud,
      ),
      isNull,
    );
  });

  test('picks the first supported ABI asset for the channel', () {
    final assets = [
      const GithubAsset(
        name: 'app-armeabi-v7a-foss-release.apk',
        downloadUrl: 'https://example.test/v7a',
      ),
      const GithubAsset(
        name: 'app-arm64-v8a-foss-release.apk',
        downloadUrl: 'https://example.test/v8a',
      ),
      const GithubAsset(
        name: 'cloud-arm64-v8a-debug.apk',
        downloadUrl: 'https://example.test/test',
      ),
    ];

    expect(
      selectAbiAsset(
        assets: assets,
        channel: HisabDistribution.foss,
        supportedAbis: const ['arm64-v8a', 'armeabi-v7a'],
      )?.name,
      'app-arm64-v8a-foss-release.apk',
    );
    expect(
      selectAbiAsset(
        assets: assets,
        channel: HisabDistribution.test,
        supportedAbis: const ['arm64-v8a'],
      )?.name,
      'cloud-arm64-v8a-debug.apk',
    );
    expect(
      selectAbiAsset(
        assets: assets,
        channel: HisabDistribution.foss,
        supportedAbis: const ['x86_64'],
      ),
      isNull,
    );
  });

  test('compares semantic versions and build numbers', () {
    expect(
      isNewerRelease(
        remoteVersion: '1.2.4',
        installedVersion: '1.2.3',
        installedBuild: 10,
      ),
      isTrue,
    );
    expect(
      isNewerRelease(
        remoteVersion: '1.2.3',
        installedVersion: '1.2.3',
        remoteBuild: 11,
        installedBuild: 10,
      ),
      isTrue,
    );
    expect(
      isNewerRelease(
        remoteVersion: '1.2.3',
        installedVersion: '1.2.3',
        installedBuild: 10,
      ),
      isFalse,
    );
    expect(
      isNewerRelease(
        remoteVersion: '1.2.2',
        installedVersion: '1.2.3',
        remoteBuild: 99,
        installedBuild: 10,
      ),
      isFalse,
    );
  });

  test('parses checksums and update.json', () {
    final sums = parseSha256Sums(
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  app-arm64-v8a-foss-release.apk\n'
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb *cloud-arm64-v8a-debug.apk\n',
    );
    expect(
      sums['app-arm64-v8a-foss-release.apk'],
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    );
    final meta = parseUpdateJson({
      'version': '1.2.4',
      'versionCode': 20,
      'checksums': {
        'app-arm64-v8a-foss-release.apk':
            'CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC',
      },
    });
    expect(meta.version, '1.2.4');
    expect(meta.versionCode, 20);
    expect(
      meta.checksums['app-arm64-v8a-foss-release.apk'],
      'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
    );
  });

  test('builds an offer only for a newer matching asset', () {
    final release = _release(
      tag: 'v1.2.4',
      assets: ['app-arm64-v8a-foss-release.apk', 'SHA256SUMS'],
    );
    final offer = offerFromRelease(
      release: release,
      channel: HisabDistribution.foss,
      supportedAbis: const ['arm64-v8a'],
      installedVersion: '1.2.3',
      installedBuild: 10,
      metadata: const UpdateMetadata(
        version: '1.2.4',
        versionCode: 12,
        checksums: {
          'app-arm64-v8a-foss-release.apk': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        },
      ),
    );
    expect(offer, isNotNull);
    expect(offer!.kind, AppUpdateKind.githubApk);
    expect(offer.version, '1.2.4');
    expect(offer.sha256, startsWith('aaaa'));

    expect(
      offerFromRelease(
        release: release,
        channel: HisabDistribution.foss,
        supportedAbis: const ['arm64-v8a'],
        installedVersion: '1.2.4',
        installedBuild: 12,
        metadata: const UpdateMetadata(version: '1.2.4', versionCode: 12),
      ),
      isNull,
    );
  });

  test('parses GitHub release JSON', () {
    final release = GithubRelease.fromJson({
      'tag_name': 'v1.2.4-test',
      'prerelease': true,
      'body': 'hello',
      'assets': [
        {
          'name': 'cloud-arm64-v8a-debug.apk',
          'browser_download_url': 'https://example.test/apk',
          'size': 8,
        },
      ],
    });
    expect(release.tag, 'v1.2.4-test');
    expect(release.assets.single.name, 'cloud-arm64-v8a-debug.apk');
  });
}
