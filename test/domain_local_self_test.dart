import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/domain/domain.dart';
import 'package:hisab/domain/local_self.dart';

final _now = DateTime(2026, 12);

Group _group({String? ownerId}) => Group(
  id: 'g1',
  name: 'Trip',
  currencyCode: 'SAR',
  ownerId: ownerId,
  createdAt: _now,
  updatedAt: _now,
);

Participant _person(String id, int order) => Participant(
  id: id,
  groupId: 'g1',
  name: id,
  order: order,
  createdAt: _now,
  updatedAt: _now,
);

void main() {
  test('you are the participant created with the group', () {
    expect(
      localSelfParticipantId(_group(), [_person('sara', 1), _person('me', 0)]),
      'me',
    );
  });

  test('nobody becomes you after that participant is deleted', () {
    expect(
      localSelfParticipantId(_group(), [
        _person('sara', 1),
        _person('omar', 2),
      ]),
      isNull,
    );
  });

  test('you are unknown in a group owned by an account', () {
    expect(
      localSelfParticipantId(_group(ownerId: 'user'), [_person('someone', 0)]),
      isNull,
    );
  });
}
