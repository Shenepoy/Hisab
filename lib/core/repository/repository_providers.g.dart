// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'repository_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(groupRepository)
final groupRepositoryProvider = GroupRepositoryProvider._();

final class GroupRepositoryProvider
    extends
        $FunctionalProvider<
          IGroupRepository,
          IGroupRepository,
          IGroupRepository
        >
    with $Provider<IGroupRepository> {
  GroupRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'groupRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$groupRepositoryHash();

  @$internal
  @override
  $ProviderElement<IGroupRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  IGroupRepository create(Ref ref) {
    return groupRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IGroupRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<IGroupRepository>(value),
    );
  }
}

String _$groupRepositoryHash() => r'3a89fa4eb862de5bfed98285e0e73c6384e75006';

@ProviderFor(participantRepository)
final participantRepositoryProvider = ParticipantRepositoryProvider._();

final class ParticipantRepositoryProvider
    extends
        $FunctionalProvider<
          IParticipantRepository,
          IParticipantRepository,
          IParticipantRepository
        >
    with $Provider<IParticipantRepository> {
  ParticipantRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'participantRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$participantRepositoryHash();

  @$internal
  @override
  $ProviderElement<IParticipantRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  IParticipantRepository create(Ref ref) {
    return participantRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IParticipantRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<IParticipantRepository>(value),
    );
  }
}

String _$participantRepositoryHash() =>
    r'609091fa7a99bb69c269f483f32fa94f7f7bec40';

@ProviderFor(expenseRepository)
final expenseRepositoryProvider = ExpenseRepositoryProvider._();

final class ExpenseRepositoryProvider
    extends
        $FunctionalProvider<
          IExpenseRepository,
          IExpenseRepository,
          IExpenseRepository
        >
    with $Provider<IExpenseRepository> {
  ExpenseRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'expenseRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$expenseRepositoryHash();

  @$internal
  @override
  $ProviderElement<IExpenseRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  IExpenseRepository create(Ref ref) {
    return expenseRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IExpenseRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<IExpenseRepository>(value),
    );
  }
}

String _$expenseRepositoryHash() => r'9232e188e3a8a2aaa79d8e36b37ee5b5298f5a73';

@ProviderFor(householdBalanceReassignmentRepository)
final householdBalanceReassignmentRepositoryProvider =
    HouseholdBalanceReassignmentRepositoryProvider._();

final class HouseholdBalanceReassignmentRepositoryProvider
    extends
        $FunctionalProvider<
          IHouseholdBalanceReassignmentRepository,
          IHouseholdBalanceReassignmentRepository,
          IHouseholdBalanceReassignmentRepository
        >
    with $Provider<IHouseholdBalanceReassignmentRepository> {
  HouseholdBalanceReassignmentRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'householdBalanceReassignmentRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() =>
      _$householdBalanceReassignmentRepositoryHash();

  @$internal
  @override
  $ProviderElement<IHouseholdBalanceReassignmentRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  IHouseholdBalanceReassignmentRepository create(Ref ref) {
    return householdBalanceReassignmentRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IHouseholdBalanceReassignmentRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<IHouseholdBalanceReassignmentRepository>(value),
    );
  }
}

String _$householdBalanceReassignmentRepositoryHash() =>
    r'f39f74f5834ebee5f3ea44af1534ba32a9c14f89';

@ProviderFor(tagRepository)
final tagRepositoryProvider = TagRepositoryProvider._();

final class TagRepositoryProvider
    extends $FunctionalProvider<ITagRepository, ITagRepository, ITagRepository>
    with $Provider<ITagRepository> {
  TagRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'tagRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$tagRepositoryHash();

  @$internal
  @override
  $ProviderElement<ITagRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ITagRepository create(Ref ref) {
    return tagRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ITagRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ITagRepository>(value),
    );
  }
}

String _$tagRepositoryHash() => r'8ac8818534b9eb060aec7d81ed1aad99ecd7ce89';

@ProviderFor(groupMemberRepository)
final groupMemberRepositoryProvider = GroupMemberRepositoryProvider._();

final class GroupMemberRepositoryProvider
    extends
        $FunctionalProvider<
          IGroupMemberRepository,
          IGroupMemberRepository,
          IGroupMemberRepository
        >
    with $Provider<IGroupMemberRepository> {
  GroupMemberRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'groupMemberRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$groupMemberRepositoryHash();

  @$internal
  @override
  $ProviderElement<IGroupMemberRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  IGroupMemberRepository create(Ref ref) {
    return groupMemberRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IGroupMemberRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<IGroupMemberRepository>(value),
    );
  }
}

String _$groupMemberRepositoryHash() =>
    r'9087c5d7cb49bd87ed249198c8a33243f6937777';

@ProviderFor(groupInviteRepository)
final groupInviteRepositoryProvider = GroupInviteRepositoryProvider._();

final class GroupInviteRepositoryProvider
    extends
        $FunctionalProvider<
          IGroupInviteRepository,
          IGroupInviteRepository,
          IGroupInviteRepository
        >
    with $Provider<IGroupInviteRepository> {
  GroupInviteRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'groupInviteRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$groupInviteRepositoryHash();

  @$internal
  @override
  $ProviderElement<IGroupInviteRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  IGroupInviteRepository create(Ref ref) {
    return groupInviteRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IGroupInviteRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<IGroupInviteRepository>(value),
    );
  }
}

String _$groupInviteRepositoryHash() =>
    r'e928d2c6d857a09193c7a18e8fd9a457e5748e7a';

/// Payment destinations are private-cloud-only, but the provider stays behind
/// the repository seam so the profile and settlement UI never knows about
/// Supabase or the sync adapter.

@ProviderFor(paymentDestinationRepository)
final paymentDestinationRepositoryProvider =
    PaymentDestinationRepositoryProvider._();

/// Payment destinations are private-cloud-only, but the provider stays behind
/// the repository seam so the profile and settlement UI never knows about
/// Supabase or the sync adapter.

final class PaymentDestinationRepositoryProvider
    extends
        $FunctionalProvider<
          IPaymentDestinationRepository,
          IPaymentDestinationRepository,
          IPaymentDestinationRepository
        >
    with $Provider<IPaymentDestinationRepository> {
  /// Payment destinations are private-cloud-only, but the provider stays behind
  /// the repository seam so the profile and settlement UI never knows about
  /// Supabase or the sync adapter.
  PaymentDestinationRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'paymentDestinationRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$paymentDestinationRepositoryHash();

  @$internal
  @override
  $ProviderElement<IPaymentDestinationRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  IPaymentDestinationRepository create(Ref ref) {
    return paymentDestinationRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IPaymentDestinationRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<IPaymentDestinationRepository>(
        value,
      ),
    );
  }
}

String _$paymentDestinationRepositoryHash() =>
    r'705af19a64113ccfd64a8d2a8477b9451c58dfb1';

@ProviderFor(userNotificationRepository)
final userNotificationRepositoryProvider =
    UserNotificationRepositoryProvider._();

final class UserNotificationRepositoryProvider
    extends
        $FunctionalProvider<
          IUserNotificationRepository,
          IUserNotificationRepository,
          IUserNotificationRepository
        >
    with $Provider<IUserNotificationRepository> {
  UserNotificationRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'userNotificationRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$userNotificationRepositoryHash();

  @$internal
  @override
  $ProviderElement<IUserNotificationRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  IUserNotificationRepository create(Ref ref) {
    return userNotificationRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(IUserNotificationRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<IUserNotificationRepository>(value),
    );
  }
}

String _$userNotificationRepositoryHash() =>
    r'93d720f428d9c0962eff46ba8fc7580ad1e00778';
