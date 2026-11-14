import 'package:http/http.dart' as http;

import 'apk_installer.dart';
import 'app_update_models.dart';
import 'github_apk_update_source.dart';

AppUpdateSource createGithubApkUpdateSource({
  http.Client? client,
  ApkInstaller? installer,
}) {
  return GithubApkUpdateSource(client: client, installer: installer);
}
