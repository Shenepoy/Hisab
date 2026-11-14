import 'package:http/http.dart' as http;

import 'apk_installer.dart';
import 'app_update_models.dart';

AppUpdateSource createGithubApkUpdateSource({
  http.Client? client,
  ApkInstaller? installer,
}) {
  return const NoopUpdateSource();
}
