import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/features/groups/utils/people_row_membership.dart';

void main() {
  final now = DateTime(2026, 9, 18);
  const ownerId = '08803c42-15df-47f8-90ee-d02333930326';

  GroupMember ownerMember() => GroupMember(
    id: 'm1',
    groupId: 'g1',
    userId: ownerId,
    role: 'owner',
    participantId: 'p1',
    joinedAt: now,
  );

  test('owner with userId and no local member row is not Left after login', () {
    final status = peopleRowMembership(
      linkedMember: null,
      participantUserId: ownerId,
      leftAt: null,
      groupOwnerId: ownerId,
    );

    expect(status.isLeft, isFalse);
    expect(status.muted, isFalse);
    expect(status.roleKey, 'group_owner');
  });

  test('linked owner member shows owner, not Left', () {
    final status = peopleRowMembership(
      linkedMember: ownerMember(),
      participantUserId: ownerId,
      leftAt: null,
      groupOwnerId: ownerId,
    );

    expect(status.isLeft, isFalse);
    expect(status.roleKey, 'group_owner');
  });

  test('participant with leftAt set is Left', () {
    final status = peopleRowMembership(
      linkedMember: null,
      participantUserId: ownerId,
      leftAt: now,
      groupOwnerId: ownerId,
    );

    expect(status.isLeft, isTrue);
    expect(status.muted, isTrue);
    expect(status.roleKey, 'left');
  });

  test('standalone person with no userId is not Left', () {
    final status = peopleRowMembership(
      linkedMember: null,
      participantUserId: null,
      leftAt: null,
      groupOwnerId: ownerId,
    );

    expect(status.isLeft, isFalse);
    expect(status.roleKey, isNull);
  });
}
