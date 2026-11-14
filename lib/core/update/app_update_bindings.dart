/// Selects the update source for the compiled product channel.
library;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../build_env.dart';
import 'apk_installer.dart';
import 'app_update_models.dart';
import 'app_update_registry.dart';
import 'github_apk_factory_stub.dart'
    if (dart.library.io) 'github_apk_factory_io.dart';

AppUpdateSource createConfiguredSource({
  http.Client? client,
  ApkInstaller? installer,
}) {
  if (kIsWeb) return const NoopUpdateSource();
  switch (hisabDistribution) {
    case HisabDistribution.cloud:
      return createStoreUpdateSource();
    case HisabDistribution.foss:
    case HisabDistribution.test:
      if (defaultTargetPlatform != TargetPlatform.android) {
        return const NoopUpdateSource();
      }
      return createGithubApkUpdateSource(client: client, installer: installer);
  }
}
