/// Optional store-update factory so FOSS never imports Play/StoreKit plugins.
library;

import 'app_update_models.dart';

AppUpdateSource Function()? registeredStoreSourceFactory;

AppUpdateSource createStoreUpdateSource() {
  return registeredStoreSourceFactory?.call() ?? const NoopUpdateSource();
}
