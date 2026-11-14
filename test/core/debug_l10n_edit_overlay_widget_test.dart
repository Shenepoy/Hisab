import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/debug/debug_l10n_edit_overlay.dart';
import 'package:hisab/core/debug/debug_l10n_overrides.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DebugL10nOverrides.instance.debugReset();
  });

  testWidgets('edit overlay still delivers taps to wrapped content', (
    tester,
  ) async {
    var tapped = false;
    final navigatorKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          navigatorKey: navigatorKey,
          home: Builder(
            builder: (context) => DebugL10nEditOverlay(
              localeContext: context,
              navigatorKey: navigatorKey,
              child: Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => tapped = true,
                    child: const Text('Go'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Go'));
    await tester.pump();

    expect(tapped, isTrue);
    expect(
      find.text('Localization edit mode — long-press text to edit'),
      findsOneWidget,
    );
  });

  testWidgets('banner does not block app bar actions', (tester) async {
    var tapped = false;
    final navigatorKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          navigatorKey: navigatorKey,
          home: Builder(
            builder: (context) => DebugL10nEditOverlay(
              localeContext: context,
              navigatorKey: navigatorKey,
              child: Scaffold(
                appBar: AppBar(
                  title: const Text('Title'),
                  actions: [
                    IconButton(
                      tooltip: 'Search',
                      onPressed: () => tapped = true,
                      icon: const Icon(Icons.search),
                    ),
                  ],
                ),
                body: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets('exit control still turns edit mode off', (tester) async {
    DebugL10nOverrides.instance.editMode = true;
    final navigatorKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          navigatorKey: navigatorKey,
          home: Builder(
            builder: (context) => DebugL10nEditOverlay(
              localeContext: context,
              navigatorKey: navigatorKey,
              child: const Scaffold(body: SizedBox.expand()),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Exit localization edit mode'));
    await tester.pump();
    expect(DebugL10nOverrides.instance.editMode, isFalse);
  });
}
