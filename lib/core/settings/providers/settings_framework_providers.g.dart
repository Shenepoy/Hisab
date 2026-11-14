// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settings_framework_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// App-owned provider for [SettingsProviders]. Override in main with the result of [initializeHisabSettings].
/// Use this in UI (e.g. settings page) to avoid depending on the framework's provider symbol.

@ProviderFor(hisabSettingsProviders)
final hisabSettingsProvidersProvider = HisabSettingsProvidersProvider._();

/// App-owned provider for [SettingsProviders]. Override in main with the result of [initializeHisabSettings].
/// Use this in UI (e.g. settings page) to avoid depending on the framework's provider symbol.

final class HisabSettingsProvidersProvider
    extends
        $FunctionalProvider<
          SettingsProviders?,
          SettingsProviders?,
          SettingsProviders?
        >
    with $Provider<SettingsProviders?> {
  /// App-owned provider for [SettingsProviders]. Override in main with the result of [initializeHisabSettings].
  /// Use this in UI (e.g. settings page) to avoid depending on the framework's provider symbol.
  HisabSettingsProvidersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'hisabSettingsProvidersProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$hisabSettingsProvidersHash();

  @$internal
  @override
  $ProviderElement<SettingsProviders?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SettingsProviders? create(Ref ref) {
    return hisabSettingsProviders(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SettingsProviders? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SettingsProviders?>(value),
    );
  }
}

String _$hisabSettingsProvidersHash() =>
    r'dda64f95490bc8e73116dfc4b674c47cd8bfefb0';

@ProviderFor(onboardingCompleted)
final onboardingCompletedProvider = OnboardingCompletedProvider._();

final class OnboardingCompletedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  OnboardingCompletedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'onboardingCompletedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$onboardingCompletedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return onboardingCompleted(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$onboardingCompletedHash() =>
    r'2b1c03b667c5c731cecfaf7616d08e1f6d4be699';

@ProviderFor(localOnly)
final localOnlyProvider = LocalOnlyProvider._();

final class LocalOnlyProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  LocalOnlyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localOnlyProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localOnlyHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return localOnly(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$localOnlyHash() => r'593d279a7cb81d4a3cdd1104e8ea7439ced5990c';

/// When true, app uses only local storage. When config is missing, effectively true.

@ProviderFor(effectiveLocalOnly)
final effectiveLocalOnlyProvider = EffectiveLocalOnlyProvider._();

/// When true, app uses only local storage. When config is missing, effectively true.

final class EffectiveLocalOnlyProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// When true, app uses only local storage. When config is missing, effectively true.
  EffectiveLocalOnlyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'effectiveLocalOnlyProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$effectiveLocalOnlyHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return effectiveLocalOnly(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$effectiveLocalOnlyHash() =>
    r'1375fdc2ef0989d42ff842cb9bbdf3be9438ac50';

@ProviderFor(receiptScanMode)
final receiptScanModeProvider = ReceiptScanModeProvider._();

final class ReceiptScanModeProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  ReceiptScanModeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'receiptScanModeProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$receiptScanModeHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return receiptScanMode(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$receiptScanModeHash() => r'6a3c82d9b558dee8e59728e627f4c2866b2a8eb6';

@ProviderFor(receiptAiProvider)
final receiptAiProviderProvider = ReceiptAiProviderProvider._();

final class ReceiptAiProviderProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  ReceiptAiProviderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'receiptAiProviderProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$receiptAiProviderHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return receiptAiProvider(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$receiptAiProviderHash() => r'54195a02ab399487e23ee11d3d520a1c34a85568';

@ProviderFor(geminiApiKey)
final geminiApiKeyProvider = GeminiApiKeyProvider._();

final class GeminiApiKeyProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  GeminiApiKeyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'geminiApiKeyProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$geminiApiKeyHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return geminiApiKey(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$geminiApiKeyHash() => r'197314ed56e2a5ea5cf8572f6bf5ac232aa63644';

@ProviderFor(openaiApiKey)
final openaiApiKeyProvider = OpenaiApiKeyProvider._();

final class OpenaiApiKeyProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  OpenaiApiKeyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'openaiApiKeyProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$openaiApiKeyHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return openaiApiKey(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$openaiApiKeyHash() => r'9e80deccbe891639df1748997134aff5cd3213a9';

@ProviderFor(themeMode)
final themeModeProvider = ThemeModeProvider._();

final class ThemeModeProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  ThemeModeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'themeModeProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$themeModeHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return themeMode(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$themeModeHash() => r'667cf4a837745c594e2c5a0d7647113817220a52';

@ProviderFor(themeScheme)
final themeSchemeProvider = ThemeSchemeProvider._();

final class ThemeSchemeProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  ThemeSchemeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'themeSchemeProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$themeSchemeHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return themeScheme(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$themeSchemeHash() => r'1279f10ffdf1be3bd3e103877adc109abd3456c0';

@ProviderFor(themeColor)
final themeColorProvider = ThemeColorProvider._();

final class ThemeColorProvider extends $FunctionalProvider<int, int, int>
    with $Provider<int> {
  ThemeColorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'themeColorProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$themeColorHash();

  @$internal
  @override
  $ProviderElement<int> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int create(Ref ref) {
    return themeColor(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$themeColorHash() => r'd8de53787da6f4df3d07c8e9a820442f47544809';

@ProviderFor(language)
final languageProvider = LanguageProvider._();

final class LanguageProvider extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  LanguageProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'languageProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$languageHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return language(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$languageHash() => r'05ad185bfb07d659823019923fe5b9475dc962b7';

@ProviderFor(favoriteCurrencies)
final favoriteCurrenciesProvider = FavoriteCurrenciesProvider._();

final class FavoriteCurrenciesProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  FavoriteCurrenciesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'favoriteCurrenciesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$favoriteCurrenciesHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return favoriteCurrencies(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$favoriteCurrenciesHash() =>
    r'9306918f4bdde5c7aaa548a24133f65222b74e67';

@ProviderFor(displayCurrency)
final displayCurrencyProvider = DisplayCurrencyProvider._();

final class DisplayCurrencyProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  DisplayCurrencyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'displayCurrencyProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$displayCurrencyHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return displayCurrency(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$displayCurrencyHash() => r'c8fa74b09b1b952a5982d1faddddb8698a39b7c5';

@ProviderFor(fontSizeScale)
final fontSizeScaleProvider = FontSizeScaleProvider._();

final class FontSizeScaleProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  FontSizeScaleProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'fontSizeScaleProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$fontSizeScaleHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return fontSizeScale(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$fontSizeScaleHash() => r'8a20204a46a361746e07cba5a1f0c6c1b3187e6f';

@ProviderFor(use24HourFormat)
final use24HourFormatProvider = Use24HourFormatProvider._();

final class Use24HourFormatProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  Use24HourFormatProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'use24HourFormatProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$use24HourFormatHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return use24HourFormat(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$use24HourFormatHash() => r'1d0dedb6f9ad10dcdc5dc1a32ba5dbb2a294bab8';

@ProviderFor(subtleAccents)
final subtleAccentsProvider = SubtleAccentsProvider._();

final class SubtleAccentsProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  SubtleAccentsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'subtleAccentsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$subtleAccentsHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return subtleAccents(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$subtleAccentsHash() => r'3c74b83318a46d155f10c0e12272ba35c33bfce1';

@ProviderFor(extraAnimationsEnabled)
final extraAnimationsEnabledProvider = ExtraAnimationsEnabledProvider._();

final class ExtraAnimationsEnabledProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ExtraAnimationsEnabledProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'extraAnimationsEnabledProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$extraAnimationsEnabledHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return extraAnimationsEnabled(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$extraAnimationsEnabledHash() =>
    r'880fb9034d62694426b915aa785b932e66f1ae89';

@ProviderFor(authUserProfile)
final authUserProfileProvider = AuthUserProfileProvider._();

final class AuthUserProfileProvider
    extends
        $FunctionalProvider<
          AsyncValue<AuthUserProfile?>,
          AuthUserProfile?,
          FutureOr<AuthUserProfile?>
        >
    with $FutureModifier<AuthUserProfile?>, $FutureProvider<AuthUserProfile?> {
  AuthUserProfileProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authUserProfileProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authUserProfileHash();

  @$internal
  @override
  $FutureProviderElement<AuthUserProfile?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<AuthUserProfile?> create(Ref ref) {
    return authUserProfile(ref);
  }
}

String _$authUserProfileHash() => r'62c592fd7f30df515f6cdb134ae7adc1f8ca29e2';

@ProviderFor(telemetryEnabled)
final telemetryEnabledProvider = TelemetryEnabledProvider._();

final class TelemetryEnabledProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  TelemetryEnabledProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'telemetryEnabledProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$telemetryEnabledHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return telemetryEnabled(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$telemetryEnabledHash() => r'a6a0a33d9a26855661d54d6f71e68d5ec7cab33c';

@ProviderFor(notificationsEnabled)
final notificationsEnabledProvider = NotificationsEnabledProvider._();

final class NotificationsEnabledProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  NotificationsEnabledProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationsEnabledProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationsEnabledHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return notificationsEnabled(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$notificationsEnabledHash() =>
    r'd2accaf7ba61744fc47169cb415cc979e6fecdb7';

@ProviderFor(scannerEnabled)
final scannerEnabledProvider = ScannerEnabledProvider._();

final class ScannerEnabledProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ScannerEnabledProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerEnabledProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerEnabledHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return scannerEnabled(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$scannerEnabledHash() => r'275d69e36d016097b5fe02669eb02426fbedb011';

@ProviderFor(scannerLocationEnabled)
final scannerLocationEnabledProvider = ScannerLocationEnabledProvider._();

final class ScannerLocationEnabledProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ScannerLocationEnabledProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerLocationEnabledProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerLocationEnabledHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return scannerLocationEnabled(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$scannerLocationEnabledHash() =>
    r'6f11b845c2516f1ea5b8697515b9b942e12bef1a';

/// Opt-in OS screenshot → report prompt (iOS / Android 14+).

@ProviderFor(screenshotReportPromptEnabled)
final screenshotReportPromptEnabledProvider =
    ScreenshotReportPromptEnabledProvider._();

/// Opt-in OS screenshot → report prompt (iOS / Android 14+).

final class ScreenshotReportPromptEnabledProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Opt-in OS screenshot → report prompt (iOS / Android 14+).
  ScreenshotReportPromptEnabledProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'screenshotReportPromptEnabledProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$screenshotReportPromptEnabledHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return screenshotReportPromptEnabled(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$screenshotReportPromptEnabledHash() =>
    r'6d019c959095652961a0588baffc5bd50c0ee91e';

@ProviderFor(expenseFormFullFeatures)
final expenseFormFullFeaturesProvider = ExpenseFormFullFeaturesProvider._();

final class ExpenseFormFullFeaturesProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ExpenseFormFullFeaturesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'expenseFormFullFeaturesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$expenseFormFullFeaturesHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return expenseFormFullFeatures(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$expenseFormFullFeaturesHash() =>
    r'9d8cf0c3ba7f994110ad662ff2a2267b84121f1b';

@ProviderFor(expenseFormExpandDescription)
final expenseFormExpandDescriptionProvider =
    ExpenseFormExpandDescriptionProvider._();

final class ExpenseFormExpandDescriptionProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ExpenseFormExpandDescriptionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'expenseFormExpandDescriptionProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$expenseFormExpandDescriptionHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return expenseFormExpandDescription(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$expenseFormExpandDescriptionHash() =>
    r'2b242e70ccee260f787b7919362324ff72c89698';

@ProviderFor(expenseFormAutoLocation)
final expenseFormAutoLocationProvider = ExpenseFormAutoLocationProvider._();

final class ExpenseFormAutoLocationProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ExpenseFormAutoLocationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'expenseFormAutoLocationProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$expenseFormAutoLocationHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return expenseFormAutoLocation(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$expenseFormAutoLocationHash() =>
    r'cc0a1abb963be0266b7974d504f67044af7520e8';

@ProviderFor(expenseFormExpandBillBreakdown)
final expenseFormExpandBillBreakdownProvider =
    ExpenseFormExpandBillBreakdownProvider._();

final class ExpenseFormExpandBillBreakdownProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ExpenseFormExpandBillBreakdownProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'expenseFormExpandBillBreakdownProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$expenseFormExpandBillBreakdownHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return expenseFormExpandBillBreakdown(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$expenseFormExpandBillBreakdownHash() =>
    r'12c230c9d0faf5db26acd8755c0efca568efd468';

@ProviderFor(homeListDisplay)
final homeListDisplayProvider = HomeListDisplayProvider._();

final class HomeListDisplayProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  HomeListDisplayProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeListDisplayProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeListDisplayHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return homeListDisplay(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$homeListDisplayHash() => r'ffcfa9791b77d9b46f55d0a5ab9d4a4356a732b3';

@ProviderFor(homeListSort)
final homeListSortProvider = HomeListSortProvider._();

final class HomeListSortProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  HomeListSortProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeListSortProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeListSortHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return homeListSort(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$homeListSortHash() => r'5f43b3f4e516bdaa6615c0278f535f95304d614e';

@ProviderFor(homeListCustomOrder)
final homeListCustomOrderProvider = HomeListCustomOrderProvider._();

final class HomeListCustomOrderProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  HomeListCustomOrderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeListCustomOrderProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeListCustomOrderHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return homeListCustomOrder(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$homeListCustomOrderHash() =>
    r'd7294b740c19c116d6f8402525e79b77eb0d9be4';

@ProviderFor(homeListPinnedIds)
final homeListPinnedIdsProvider = HomeListPinnedIdsProvider._();

final class HomeListPinnedIdsProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  HomeListPinnedIdsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeListPinnedIdsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeListPinnedIdsHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return homeListPinnedIds(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$homeListPinnedIdsHash() => r'16de68f4055ca31dc873a4b9befc6f301feda32e';

@ProviderFor(homeListShowCreatedAt)
final homeListShowCreatedAtProvider = HomeListShowCreatedAtProvider._();

final class HomeListShowCreatedAtProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  HomeListShowCreatedAtProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeListShowCreatedAtProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeListShowCreatedAtHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return homeListShowCreatedAt(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$homeListShowCreatedAtHash() =>
    r'355c15be3fe08f08c129173cebbe293bced20ba2';
