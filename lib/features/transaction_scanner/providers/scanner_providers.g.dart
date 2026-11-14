// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'scanner_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Feature-local SQLite adapter. Lives here so core/repository does not import
/// the scanner module.

@ProviderFor(scannerRepository)
final scannerRepositoryProvider = ScannerRepositoryProvider._();

/// Feature-local SQLite adapter. Lives here so core/repository does not import
/// the scanner module.

final class ScannerRepositoryProvider
    extends
        $FunctionalProvider<
          ScannerRepository,
          ScannerRepository,
          ScannerRepository
        >
    with $Provider<ScannerRepository> {
  /// Feature-local SQLite adapter. Lives here so core/repository does not import
  /// the scanner module.
  ScannerRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerRepositoryHash();

  @$internal
  @override
  $ProviderElement<ScannerRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ScannerRepository create(Ref ref) {
    return scannerRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ScannerRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ScannerRepository>(value),
    );
  }
}

String _$scannerRepositoryHash() => r'13cf5631a59ec2137f307c24d095403b8c1746f6';

/// Confidence threshold for automatically adding newly captured drafts.
/// Null means the normal manual-review flow remains enabled.

@ProviderFor(scannerAutoConfirmThreshold)
final scannerAutoConfirmThresholdProvider =
    ScannerAutoConfirmThresholdProvider._();

/// Confidence threshold for automatically adding newly captured drafts.
/// Null means the normal manual-review flow remains enabled.

final class ScannerAutoConfirmThresholdProvider
    extends $FunctionalProvider<double?, double?, double?>
    with $Provider<double?> {
  /// Confidence threshold for automatically adding newly captured drafts.
  /// Null means the normal manual-review flow remains enabled.
  ScannerAutoConfirmThresholdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerAutoConfirmThresholdProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerAutoConfirmThresholdHash();

  @$internal
  @override
  $ProviderElement<double?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  double? create(Ref ref) {
    return scannerAutoConfirmThreshold(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(double? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<double?>(value),
    );
  }
}

String _$scannerAutoConfirmThresholdHash() =>
    r'd35f3c3af1c30707fe3678f9f50ff9025ad3459b';

/// Configured scanner group, else first personal group, else first group.

@ProviderFor(scannerFallbackGroupId)
final scannerFallbackGroupIdProvider = ScannerFallbackGroupIdProvider._();

/// Configured scanner group, else first personal group, else first group.

final class ScannerFallbackGroupIdProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// Configured scanner group, else first personal group, else first group.
  ScannerFallbackGroupIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerFallbackGroupIdProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerFallbackGroupIdHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return scannerFallbackGroupId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$scannerFallbackGroupIdHash() =>
    r'973b0d896f42ade08aa2c66bc07eede2a2915f3c';

/// Live count of pending drafts (badges). Updates on every local write.

@ProviderFor(pendingDraftCount)
final pendingDraftCountProvider = PendingDraftCountProvider._();

/// Live count of pending drafts (badges). Updates on every local write.

final class PendingDraftCountProvider
    extends $FunctionalProvider<AsyncValue<int>, int, Stream<int>>
    with $FutureModifier<int>, $StreamProvider<int> {
  /// Live count of pending drafts (badges). Updates on every local write.
  PendingDraftCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingDraftCountProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingDraftCountHash();

  @$internal
  @override
  $StreamProviderElement<int> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<int> create(Ref ref) {
    return pendingDraftCount(ref);
  }
}

String _$pendingDraftCountHash() => r'83b825dd062edee05a2cbcd9a2d451d03264e6e5';

/// Live pending counts keyed by destination group id. Drafts without a
/// destination are attributed to the fallback group.

@ProviderFor(pendingDraftCountByGroup)
final pendingDraftCountByGroupProvider = PendingDraftCountByGroupProvider._();

/// Live pending counts keyed by destination group id. Drafts without a
/// destination are attributed to the fallback group.

final class PendingDraftCountByGroupProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, int>>,
          Map<String, int>,
          Stream<Map<String, int>>
        >
    with $FutureModifier<Map<String, int>>, $StreamProvider<Map<String, int>> {
  /// Live pending counts keyed by destination group id. Drafts without a
  /// destination are attributed to the fallback group.
  PendingDraftCountByGroupProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingDraftCountByGroupProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingDraftCountByGroupHash();

  @$internal
  @override
  $StreamProviderElement<Map<String, int>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<Map<String, int>> create(Ref ref) {
    return pendingDraftCountByGroup(ref);
  }
}

String _$pendingDraftCountByGroupHash() =>
    r'f2db8cfcc4ecaf4c22bea3d9c69ef880174b9e32';

/// Most recent pending drafts, newest first.

@ProviderFor(pendingDrafts)
final pendingDraftsProvider = PendingDraftsProvider._();

/// Most recent pending drafts, newest first.

final class PendingDraftsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<DraftTransaction>>,
          List<DraftTransaction>,
          Stream<List<DraftTransaction>>
        >
    with
        $FutureModifier<List<DraftTransaction>>,
        $StreamProvider<List<DraftTransaction>> {
  /// Most recent pending drafts, newest first.
  PendingDraftsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingDraftsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingDraftsHash();

  @$internal
  @override
  $StreamProviderElement<List<DraftTransaction>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<DraftTransaction>> create(Ref ref) {
    return pendingDrafts(ref);
  }
}

String _$pendingDraftsHash() => r'a725d4dcdd49f8669d1be5c6fd4c7a14bbff79f0';

/// Pending drafts routed to a particular group, filtered in SQL.
///
/// Older drafts may not have a destination because they were captured before
/// the scanner destination setting was introduced. Those drafts follow the
/// same fallback destination as the home-page badge: the configured scanner
/// group, then the first personal group, then the first group.

@ProviderFor(pendingDraftsForGroup)
final pendingDraftsForGroupProvider = PendingDraftsForGroupFamily._();

/// Pending drafts routed to a particular group, filtered in SQL.
///
/// Older drafts may not have a destination because they were captured before
/// the scanner destination setting was introduced. Those drafts follow the
/// same fallback destination as the home-page badge: the configured scanner
/// group, then the first personal group, then the first group.

final class PendingDraftsForGroupProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<DraftTransaction>>,
          List<DraftTransaction>,
          Stream<List<DraftTransaction>>
        >
    with
        $FutureModifier<List<DraftTransaction>>,
        $StreamProvider<List<DraftTransaction>> {
  /// Pending drafts routed to a particular group, filtered in SQL.
  ///
  /// Older drafts may not have a destination because they were captured before
  /// the scanner destination setting was introduced. Those drafts follow the
  /// same fallback destination as the home-page badge: the configured scanner
  /// group, then the first personal group, then the first group.
  PendingDraftsForGroupProvider._({
    required PendingDraftsForGroupFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'pendingDraftsForGroupProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$pendingDraftsForGroupHash();

  @override
  String toString() {
    return r'pendingDraftsForGroupProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<DraftTransaction>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<DraftTransaction>> create(Ref ref) {
    final argument = this.argument as String;
    return pendingDraftsForGroup(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PendingDraftsForGroupProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$pendingDraftsForGroupHash() =>
    r'cc1b6314368503073ad43863e6c8591593442e4a';

/// Pending drafts routed to a particular group, filtered in SQL.
///
/// Older drafts may not have a destination because they were captured before
/// the scanner destination setting was introduced. Those drafts follow the
/// same fallback destination as the home-page badge: the configured scanner
/// group, then the first personal group, then the first group.

final class PendingDraftsForGroupFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<DraftTransaction>>, String> {
  PendingDraftsForGroupFamily._()
    : super(
        retry: null,
        name: r'pendingDraftsForGroupProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Pending drafts routed to a particular group, filtered in SQL.
  ///
  /// Older drafts may not have a destination because they were captured before
  /// the scanner destination setting was introduced. Those drafts follow the
  /// same fallback destination as the home-page badge: the configured scanner
  /// group, then the first personal group, then the first group.

  PendingDraftsForGroupProvider call(String groupId) =>
      PendingDraftsForGroupProvider._(argument: groupId, from: this);

  @override
  String toString() => r'pendingDraftsForGroupProvider';
}

@ProviderFor(draftById)
final draftByIdProvider = DraftByIdFamily._();

final class DraftByIdProvider
    extends
        $FunctionalProvider<
          AsyncValue<DraftTransaction?>,
          DraftTransaction?,
          Stream<DraftTransaction?>
        >
    with
        $FutureModifier<DraftTransaction?>,
        $StreamProvider<DraftTransaction?> {
  DraftByIdProvider._({
    required DraftByIdFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'draftByIdProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$draftByIdHash();

  @override
  String toString() {
    return r'draftByIdProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<DraftTransaction?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<DraftTransaction?> create(Ref ref) {
    final argument = this.argument as String;
    return draftById(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is DraftByIdProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$draftByIdHash() => r'395cf58a0aa9e4d0e30206b4202cc36bc90a7dc2';

final class DraftByIdFamily extends $Family
    with $FunctionalFamilyOverride<Stream<DraftTransaction?>, String> {
  DraftByIdFamily._()
    : super(
        retry: null,
        name: r'draftByIdProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  DraftByIdProvider call(String id) =>
      DraftByIdProvider._(argument: id, from: this);

  @override
  String toString() => r'draftByIdProvider';
}

/// All sender rules.

@ProviderFor(senderRules)
final senderRulesProvider = SenderRulesProvider._();

/// All sender rules.

final class SenderRulesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<SenderRule>>,
          List<SenderRule>,
          Stream<List<SenderRule>>
        >
    with $FutureModifier<List<SenderRule>>, $StreamProvider<List<SenderRule>> {
  /// All sender rules.
  SenderRulesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'senderRulesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$senderRulesHash();

  @$internal
  @override
  $StreamProviderElement<List<SenderRule>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<SenderRule>> create(Ref ref) {
    return senderRules(ref);
  }
}

String _$senderRulesHash() => r'd3f1d5d918d41f2bb8c87512e1c1c771affd9c6a';

@ProviderFor(senderRule)
final senderRuleProvider = SenderRuleFamily._();

final class SenderRuleProvider
    extends
        $FunctionalProvider<
          AsyncValue<SenderRule?>,
          SenderRule?,
          Stream<SenderRule?>
        >
    with $FutureModifier<SenderRule?>, $StreamProvider<SenderRule?> {
  SenderRuleProvider._({
    required SenderRuleFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'senderRuleProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$senderRuleHash();

  @override
  String toString() {
    return r'senderRuleProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<SenderRule?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<SenderRule?> create(Ref ref) {
    final argument = this.argument as String;
    return senderRule(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is SenderRuleProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$senderRuleHash() => r'54df3ac89d0c72786668d37896fb2a73d14ffe08';

final class SenderRuleFamily extends $Family
    with $FunctionalFamilyOverride<Stream<SenderRule?>, String> {
  SenderRuleFamily._()
    : super(
        retry: null,
        name: r'senderRuleProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  SenderRuleProvider call(String packageName) =>
      SenderRuleProvider._(argument: packageName, from: this);

  @override
  String toString() => r'senderRuleProvider';
}

/// All local filter rules (block and allow words).

@ProviderFor(scannerFilterRules)
final scannerFilterRulesProvider = ScannerFilterRulesProvider._();

/// All local filter rules (block and allow words).

final class ScannerFilterRulesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ScannerFilterRule>>,
          List<ScannerFilterRule>,
          Stream<List<ScannerFilterRule>>
        >
    with
        $FutureModifier<List<ScannerFilterRule>>,
        $StreamProvider<List<ScannerFilterRule>> {
  /// All local filter rules (block and allow words).
  ScannerFilterRulesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerFilterRulesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerFilterRulesHash();

  @$internal
  @override
  $StreamProviderElement<List<ScannerFilterRule>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ScannerFilterRule>> create(Ref ref) {
    return scannerFilterRules(ref);
  }
}

String _$scannerFilterRulesHash() =>
    r'f3273710270b6b86bb4dbead1774967245ed80b9';

@ProviderFor(senderFilterRules)
final senderFilterRulesProvider = SenderFilterRulesFamily._();

final class SenderFilterRulesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ScannerFilterRule>>,
          List<ScannerFilterRule>,
          Stream<List<ScannerFilterRule>>
        >
    with
        $FutureModifier<List<ScannerFilterRule>>,
        $StreamProvider<List<ScannerFilterRule>> {
  SenderFilterRulesProvider._({
    required SenderFilterRulesFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'senderFilterRulesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$senderFilterRulesHash();

  @override
  String toString() {
    return r'senderFilterRulesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<ScannerFilterRule>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ScannerFilterRule>> create(Ref ref) {
    final argument = this.argument as String;
    return senderFilterRules(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is SenderFilterRulesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$senderFilterRulesHash() => r'71584483e1a69f5d48194de00cab4125bb39a7e2';

final class SenderFilterRulesFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<ScannerFilterRule>>, String> {
  SenderFilterRulesFamily._()
    : super(
        retry: null,
        name: r'senderFilterRulesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  SenderFilterRulesProvider call(String packageName) =>
      SenderFilterRulesProvider._(argument: packageName, from: this);

  @override
  String toString() => r'senderFilterRulesProvider';
}

/// All scanner templates.

@ProviderFor(scannerPatterns)
final scannerPatternsProvider = ScannerPatternsProvider._();

/// All scanner templates.

final class ScannerPatternsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ScannerPattern>>,
          List<ScannerPattern>,
          Stream<List<ScannerPattern>>
        >
    with
        $FutureModifier<List<ScannerPattern>>,
        $StreamProvider<List<ScannerPattern>> {
  /// All scanner templates.
  ScannerPatternsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerPatternsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerPatternsHash();

  @$internal
  @override
  $StreamProviderElement<List<ScannerPattern>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ScannerPattern>> create(Ref ref) {
    return scannerPatterns(ref);
  }
}

String _$scannerPatternsHash() => r'd8995e1089a3863cc724e6f2b1cd2548b47fe115';

/// Templates that apply to one sender: its own plus global ones.

@ProviderFor(senderPatterns)
final senderPatternsProvider = SenderPatternsFamily._();

/// Templates that apply to one sender: its own plus global ones.

final class SenderPatternsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ScannerPattern>>,
          List<ScannerPattern>,
          Stream<List<ScannerPattern>>
        >
    with
        $FutureModifier<List<ScannerPattern>>,
        $StreamProvider<List<ScannerPattern>> {
  /// Templates that apply to one sender: its own plus global ones.
  SenderPatternsProvider._({
    required SenderPatternsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'senderPatternsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$senderPatternsHash();

  @override
  String toString() {
    return r'senderPatternsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<ScannerPattern>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ScannerPattern>> create(Ref ref) {
    final argument = this.argument as String;
    return senderPatterns(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is SenderPatternsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$senderPatternsHash() => r'd22452d5191cd337a1b133102be50d084d7e45cd';

/// Templates that apply to one sender: its own plus global ones.

final class SenderPatternsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<ScannerPattern>>, String> {
  SenderPatternsFamily._()
    : super(
        retry: null,
        name: r'senderPatternsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Templates that apply to one sender: its own plus global ones.

  SenderPatternsProvider call(String packageName) =>
      SenderPatternsProvider._(argument: packageName, from: this);

  @override
  String toString() => r'senderPatternsProvider';
}

@ProviderFor(patternById)
final patternByIdProvider = PatternByIdFamily._();

final class PatternByIdProvider
    extends
        $FunctionalProvider<
          AsyncValue<ScannerPattern?>,
          ScannerPattern?,
          Stream<ScannerPattern?>
        >
    with $FutureModifier<ScannerPattern?>, $StreamProvider<ScannerPattern?> {
  PatternByIdProvider._({
    required PatternByIdFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'patternByIdProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$patternByIdHash();

  @override
  String toString() {
    return r'patternByIdProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<ScannerPattern?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<ScannerPattern?> create(Ref ref) {
    final argument = this.argument as String;
    return patternById(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PatternByIdProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$patternByIdHash() => r'39ab9d21b2b023b08d5aa3dc7d1e2f894ec2cae6';

final class PatternByIdFamily extends $Family
    with $FunctionalFamilyOverride<Stream<ScannerPattern?>, String> {
  PatternByIdFamily._()
    : super(
        retry: null,
        name: r'patternByIdProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PatternByIdProvider call(String id) =>
      PatternByIdProvider._(argument: id, from: this);

  @override
  String toString() => r'patternByIdProvider';
}

@ProviderFor(scannerCategoryRules)
final scannerCategoryRulesProvider = ScannerCategoryRulesProvider._();

final class ScannerCategoryRulesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ScannerCategoryRule>>,
          List<ScannerCategoryRule>,
          Stream<List<ScannerCategoryRule>>
        >
    with
        $FutureModifier<List<ScannerCategoryRule>>,
        $StreamProvider<List<ScannerCategoryRule>> {
  ScannerCategoryRulesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerCategoryRulesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerCategoryRulesHash();

  @$internal
  @override
  $StreamProviderElement<List<ScannerCategoryRule>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ScannerCategoryRule>> create(Ref ref) {
    return scannerCategoryRules(ref);
  }
}

String _$scannerCategoryRulesHash() =>
    r'e81ed614c160b13987ce8815cdfe367250f3772b';

@ProviderFor(scannerLogSummary)
final scannerLogSummaryProvider = ScannerLogSummaryProvider._();

final class ScannerLogSummaryProvider
    extends
        $FunctionalProvider<
          AsyncValue<({int added, int ignored, int pending})>,
          ({int added, int ignored, int pending}),
          Stream<({int added, int ignored, int pending})>
        >
    with
        $FutureModifier<({int added, int ignored, int pending})>,
        $StreamProvider<({int added, int ignored, int pending})> {
  ScannerLogSummaryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerLogSummaryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerLogSummaryHash();

  @$internal
  @override
  $StreamProviderElement<({int added, int ignored, int pending})>
  $createElement($ProviderPointer pointer) => $StreamProviderElement(pointer);

  @override
  Stream<({int added, int ignored, int pending})> create(Ref ref) {
    return scannerLogSummary(ref);
  }
}

String _$scannerLogSummaryHash() => r'dc4681d3981b2c3cdf19dc4aeaf4fe77f2334ff8';

@ProviderFor(scannerNotificationLog)
final scannerNotificationLogProvider = ScannerNotificationLogFamily._();

final class ScannerNotificationLogProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ScannerNotificationLog>>,
          List<ScannerNotificationLog>,
          Stream<List<ScannerNotificationLog>>
        >
    with
        $FutureModifier<List<ScannerNotificationLog>>,
        $StreamProvider<List<ScannerNotificationLog>> {
  ScannerNotificationLogProvider._({
    required ScannerNotificationLogFamily super.from,
    required ScannerLogQuery super.argument,
  }) : super(
         retry: null,
         name: r'scannerNotificationLogProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$scannerNotificationLogHash();

  @override
  String toString() {
    return r'scannerNotificationLogProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<ScannerNotificationLog>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ScannerNotificationLog>> create(Ref ref) {
    final argument = this.argument as ScannerLogQuery;
    return scannerNotificationLog(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ScannerNotificationLogProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$scannerNotificationLogHash() =>
    r'def4c1d0b55dc05e0ab2daabf09258e220cc9570';

final class ScannerNotificationLogFamily extends $Family
    with
        $FunctionalFamilyOverride<
          Stream<List<ScannerNotificationLog>>,
          ScannerLogQuery
        > {
  ScannerNotificationLogFamily._()
    : super(
        retry: null,
        name: r'scannerNotificationLogProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  ScannerNotificationLogProvider call(ScannerLogQuery query) =>
      ScannerNotificationLogProvider._(argument: query, from: this);

  @override
  String toString() => r'scannerNotificationLogProvider';
}

@ProviderFor(logEntryById)
final logEntryByIdProvider = LogEntryByIdFamily._();

final class LogEntryByIdProvider
    extends
        $FunctionalProvider<
          AsyncValue<ScannerNotificationLog?>,
          ScannerNotificationLog?,
          Stream<ScannerNotificationLog?>
        >
    with
        $FutureModifier<ScannerNotificationLog?>,
        $StreamProvider<ScannerNotificationLog?> {
  LogEntryByIdProvider._({
    required LogEntryByIdFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'logEntryByIdProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$logEntryByIdHash();

  @override
  String toString() {
    return r'logEntryByIdProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<ScannerNotificationLog?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<ScannerNotificationLog?> create(Ref ref) {
    final argument = this.argument as String;
    return logEntryById(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is LogEntryByIdProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$logEntryByIdHash() => r'24cb59831ab7930b53e5807a6db78cbe2fedbc14';

final class LogEntryByIdFamily extends $Family
    with $FunctionalFamilyOverride<Stream<ScannerNotificationLog?>, String> {
  LogEntryByIdFamily._()
    : super(
        retry: null,
        name: r'logEntryByIdProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  LogEntryByIdProvider call(String id) =>
      LogEntryByIdProvider._(argument: id, from: this);

  @override
  String toString() => r'logEntryByIdProvider';
}

@ProviderFor(draftConfirmationService)
final draftConfirmationServiceProvider = DraftConfirmationServiceProvider._();

final class DraftConfirmationServiceProvider
    extends
        $FunctionalProvider<
          DraftConfirmationService,
          DraftConfirmationService,
          DraftConfirmationService
        >
    with $Provider<DraftConfirmationService> {
  DraftConfirmationServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'draftConfirmationServiceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$draftConfirmationServiceHash();

  @$internal
  @override
  $ProviderElement<DraftConfirmationService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DraftConfirmationService create(Ref ref) {
    return draftConfirmationService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DraftConfirmationService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DraftConfirmationService>(value),
    );
  }
}

String _$draftConfirmationServiceHash() =>
    r'08dbec648f3f9d6fb4ecebc6b705e0c9364eadd4';

/// Controller that bridges notification capture -> parsing -> draft creation.

@ProviderFor(scannerController)
final scannerControllerProvider = ScannerControllerProvider._();

/// Controller that bridges notification capture -> parsing -> draft creation.

final class ScannerControllerProvider
    extends
        $FunctionalProvider<
          ScannerController,
          ScannerController,
          ScannerController
        >
    with $Provider<ScannerController> {
  /// Controller that bridges notification capture -> parsing -> draft creation.
  ScannerControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scannerControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scannerControllerHash();

  @$internal
  @override
  $ProviderElement<ScannerController> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ScannerController create(Ref ref) {
    return scannerController(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ScannerController value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ScannerController>(value),
    );
  }
}

String _$scannerControllerHash() => r'7a7dd7b2a54a619ad3d0144ea4036f68698f093a';
