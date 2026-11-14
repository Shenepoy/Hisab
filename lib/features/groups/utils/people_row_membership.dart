import '../../../domain/domain.dart';

/// How a People-tab row should present membership.
///
/// "Left" is only for [leftAt] != null. A linked account without a local
/// [GroupMember] row is not a departure — that gap is common right after
/// login, before `group_members` sync lands, and in local-only mode.
class PeopleRowMembership {
  const PeopleRowMembership({
    required this.isLeft,
    required this.muted,
    this.roleKey,
  });

  final bool isLeft;
  final bool muted;

  /// Translation key: `group_owner`, `group_admin`, `group_member`, or `left`.
  final String? roleKey;
}

PeopleRowMembership peopleRowMembership({
  required GroupMember? linkedMember,
  required String? participantUserId,
  required DateTime? leftAt,
  required String? groupOwnerId,
}) {
  if (leftAt != null) {
    return const PeopleRowMembership(
      isLeft: true,
      muted: true,
      roleKey: 'left',
    );
  }
  if (linkedMember != null) {
    return PeopleRowMembership(
      isLeft: false,
      muted: false,
      roleKey: _roleKey(linkedMember.role),
    );
  }
  if (participantUserId != null &&
      groupOwnerId != null &&
      participantUserId == groupOwnerId) {
    return const PeopleRowMembership(
      isLeft: false,
      muted: false,
      roleKey: 'group_owner',
    );
  }
  return const PeopleRowMembership(isLeft: false, muted: false);
}

String? _roleKey(String role) {
  switch (role) {
    case 'owner':
      return 'group_owner';
    case 'admin':
      return 'group_admin';
    default:
      return 'group_member';
  }
}
