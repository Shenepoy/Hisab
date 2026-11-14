/// Build-time environment, supplied through `--dart-define=HISAB_ENV=...`
/// and `--dart-define=HISAB_DISTRIBUTION=...`.
///
/// Staging CI sets `HISAB_ENV=staging` and `HISAB_DISTRIBUTION=test`.
/// Production cloud sets `HISAB_DISTRIBUTION=cloud`. Public FOSS sets
/// `HISAB_DISTRIBUTION=foss`. The values are selected at compile time so a
/// production build cannot inherit staging branding or the wrong updater.
library;

/// Hosted backend environment. Staging CI sets `staging`.
const String hisabEnv = String.fromEnvironment('HISAB_ENV', defaultValue: '');

const bool isStagingBuild = hisabEnv == 'staging';

/// Shipped product channel: `foss`, `test`, or `cloud`.
const String hisabDistributionName = String.fromEnvironment(
  'HISAB_DISTRIBUTION',
  defaultValue: '',
);

/// Numeric App Store ID for the production iOS listing. Empty until listed.
const String hisabAppStoreId = String.fromEnvironment(
  'HISAB_APP_STORE_ID',
  defaultValue: '',
);

/// Translation key for the user-facing application name.
const String appNameTranslationKey = isStagingBuild
    ? 'test_app_name'
    : 'app_name';

enum HisabDistribution { foss, test, cloud }

/// Resolved product channel used by in-app updates and branding.
///
/// An explicit `HISAB_DISTRIBUTION` always wins. Otherwise staging maps to
/// test, and an unset value defaults to foss so a Play build must opt into
/// store updates.
HisabDistribution get hisabDistribution {
  switch (hisabDistributionName) {
    case 'foss':
      return HisabDistribution.foss;
    case 'test':
      return HisabDistribution.test;
    case 'cloud':
      return HisabDistribution.cloud;
    default:
      return isStagingBuild ? HisabDistribution.test : HisabDistribution.foss;
  }
}
