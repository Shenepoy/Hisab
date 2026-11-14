/// Riverpod wiring for [AppUpdateController].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_update_bindings.dart';
import 'app_update_controller.dart';
import 'app_update_models.dart';

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateState>(() {
      return AppUpdateController(
        source: createConfiguredSource(),
        autoCheck: true,
      );
    });
