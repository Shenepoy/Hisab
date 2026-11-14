import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/core/debug/debug_menu.dart';
import 'package:safaeh/safaeh.dart';
import 'package:upgrader/upgrader.dart';

void main() {
  testWidgets('debug FAB still opens the menu on a tap', (tester) async {
    var openCount = 0;
    final navigatorKey = GlobalKey<NavigatorState>();
    final router = GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: SafaehDebugMenuHost(
              onOpen: () async {
                openCount += 1;
                await openDebugMenuSheet(
                  upgrader: Upgrader(),
                  navigatorKey: navigatorKey,
                  localeContext: context,
                );
              },
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: EasyLocalization(
          path: 'assets/translations',
          supportedLocales: const [Locale('en'), Locale('ar')],
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('en'),
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );

    await tester.tap(find.byType(FloatingActionButton), warnIfMissed: false);
    await tester.pump();

    expect(openCount, 1);
  });

  testWidgets('debug menu scrolls with a mouse wheel', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final router = GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: SafaehDebugMenuHost(
              onOpen: () => openDebugMenuSheet(
                upgrader: Upgrader(),
                navigatorKey: navigatorKey,
                localeContext: context,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: EasyLocalization(
          path: 'assets/translations',
          supportedLocales: const [Locale('en'), Locale('ar')],
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('en'),
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );

    await tester.tap(find.byType(FloatingActionButton), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('On this page'), findsNothing);
    expect(find.text('Debug console'), findsOneWidget);

    final scrollables = find.byType(Scrollable);
    ScrollableState? menuScroll;
    Finder? menuScrollableFinder;
    for (var i = 0; i < scrollables.evaluate().length; i++) {
      final state = tester.state<ScrollableState>(scrollables.at(i));
      if (state.position.maxScrollExtent > 0) {
        menuScroll = state;
        menuScrollableFinder = scrollables.at(i);
        break;
      }
    }
    expect(menuScroll, isNotNull);
    expect(menuScrollableFinder, isNotNull);

    final beforeWheel = menuScroll!.position.pixels;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(menuScrollableFinder!),
        scrollDelta: const Offset(0, 420),
      ),
    );
    await tester.pumpAndSettle();
    expect(menuScroll.position.pixels, greaterThan(beforeWheel));
  });
}
