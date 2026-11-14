import 'package:upgrader/upgrader.dart';

import 'app_update_models.dart';

AppUpdateSource createPlayStoreUpdateSource({Upgrader? upgrader}) {
  return const NoopUpdateSource();
}
