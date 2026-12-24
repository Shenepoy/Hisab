import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/celebration/celebration_host.dart';

void main() {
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
