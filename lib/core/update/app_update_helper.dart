import 'package:flutter/foundation.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:url_launcher/url_launcher.dart';

import '../build_env.dart';
import '../constants/app_config.dart';

/// Obtainium opens the existing Hisab source entry when it is already being
/// tracked, or its Add App screen when it is not.
Uri get testUpdateSourceUri => Uri(
  scheme: 'obtainium',
  host: 'add',
  queryParameters: {'url': sourceCodeUrl},
);

/// Opens the Obtainium source for the staging app, falling back to the public
/// GitHub releases page when Obtainium is not installed.
Future<bool> openTestUpdateSource() async {
  if (kIsWeb ||
      !isStagingBuild ||
      defaultTargetPlatform != TargetPlatform.android) {
    return false;
  }

  try {
    if (await launchUrl(
      testUpdateSourceUri,
      mode: LaunchMode.externalApplication,
    )) {
      return true;
    }
  } catch (e) {
    Log.debug(
      'Obtainium update source unavailable; opening releases page',
      error: e,
    );
  }

  try {
    return await launchUrl(
      Uri.parse('$sourceCodeUrl/releases'),
      mode: LaunchMode.externalApplication,
    );
  } catch (e) {
    Log.debug('Opening test releases page failed', error: e);
    return false;
  }
}
