import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/debug/debug_menu.dart';

void main() {
  testWidgets('back closes the open debug navigator route', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigatorKey, home: const Text('home')),
    );
    navigatorKey.currentState!.push<void>(
      MaterialPageRoute<void>(builder: (_) => const Text('debug sheet')),
    );
    await tester.pumpAndSettle();

    expect(
      consumeDebugMenuBack(
        menuOpen: false,
        navigator: navigatorKey.currentState,
      ),
      isFalse,
    );
    expect(find.text('debug sheet'), findsOneWidget);

    expect(
      consumeDebugMenuBack(
        menuOpen: true,
        navigator: navigatorKey.currentState,
      ),
      isTrue,
    );
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(find.text('debug sheet'), findsNothing);
  });

  test('consumes back while the debug navigator is mounting', () {
    expect(consumeDebugMenuBack(menuOpen: true, navigator: null), isTrue);
    expect(consumeDebugMenuBack(menuOpen: false, navigator: null), isFalse);
  });
}
