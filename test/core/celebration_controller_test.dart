import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/celebration/celebration_controller.dart';
import 'package:hisab/core/celebration/celebration_kind.dart';

void main() {
  test('celebration controller plays requests sequentially after complete', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final bus = container.read(celebrationControllerProvider.notifier);

    bus.request(CelebrationKind.firstExpense);
    bus.request(CelebrationKind.settlement);
    bus.request(CelebrationKind.personJoined);
    expect(
      container.read(celebrationControllerProvider)?.kind,
      CelebrationKind.firstExpense,
    );

    bus.complete(container.read(celebrationControllerProvider)!);
    expect(
      container.read(celebrationControllerProvider)?.kind,
      CelebrationKind.settlement,
    );

    bus.complete(container.read(celebrationControllerProvider)!);
    expect(
      container.read(celebrationControllerProvider)?.kind,
      CelebrationKind.personJoined,
    );

    bus.complete(container.read(celebrationControllerProvider)!);
    expect(container.read(celebrationControllerProvider), isNull);
  });
}
