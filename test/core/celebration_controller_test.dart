import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/celebration/celebration_controller.dart';
import 'package:hisab/core/celebration/celebration_host.dart';
import 'package:hisab/core/celebration/celebration_kind.dart';

void main() {
  test('celebration controller plays requests sequentially after complete', () {
    final bus = CelebrationController();
    addTearDown(bus.dispose);

    bus.request(CelebrationKind.firstExpense);
    bus.request(CelebrationKind.settlement);
    bus.request(CelebrationKind.personJoined);
    expect(bus.active?.kind, CelebrationKind.firstExpense);

    bus.complete(bus.active!);
    expect(bus.active?.kind, CelebrationKind.settlement);

    bus.complete(bus.active!);
    expect(bus.active?.kind, CelebrationKind.personJoined);

    bus.complete(bus.active!);
    expect(bus.active, isNull);
  });

  testWidgets('mounts above MaterialApp, where no text direction exists', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: CelebrationHost(child: SizedBox.expand())),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(SizedBox)), const Size(800, 600));
  });
}
