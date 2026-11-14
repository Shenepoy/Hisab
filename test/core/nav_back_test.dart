import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/core/navigation/nav_back.dart';
import 'package:hisab/core/navigation/route_paths.dart';

void main() {
  group('routerCanPop', () {
    testWidgets('uses Navigator when GoRouter is absent', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              expect(routerCanPop(context), isFalse);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    });

    testWidgets('uses GoRouter when present', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Builder(
              builder: (context) {
                expect(routerCanPop(context), isFalse);
                return const SizedBox.shrink();
              },
            ),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    });

    testWidgets('back dispatcher contains async router failures', (
      tester,
    ) async {
      final dispatcher = HisabBackButtonDispatcher();
      Future<bool> failingCallback() {
        return Future<bool>.error(
          StateError('simulated GoRouter delegate failure'),
        );
      }

      dispatcher.addCallback(failingCallback);
      addTearDown(() => dispatcher.removeCallback(failingCallback));

      await expectLater(dispatcher.didPopRoute(), completion(isTrue));
    });
  });

  group('isStrictAncestorPath', () {
    test('expense detail is under group expenses', () {
      expect(
        isStrictAncestorPath('/groups/g1/expenses', '/groups/g1/expenses/e1'),
        isTrue,
      );
      expect(
        isStrictAncestorPath(
          '/groups/g1/expenses',
          '/groups/g1/expenses/e1/edit',
        ),
        isTrue,
      );
    });

    test('rejects self and siblings', () {
      expect(
        isStrictAncestorPath('/groups/g1/expenses', '/groups/g1/expenses'),
        isFalse,
      );
      expect(
        isStrictAncestorPath('/groups/g1/expenses', '/groups/g1/settings'),
        isFalse,
      );
      expect(
        isStrictAncestorPath('/groups/g1/settings', '/groups/g1/invites'),
        isFalse,
      );
    });

    test('profile expenses under profile', () {
      expect(isStrictAncestorPath('/profile', '/profile/expenses'), isTrue);
      expect(isStrictAncestorPath('/profile', '/profile'), isFalse);
    });

    test('home is ancestor of nested routes', () {
      expect(isStrictAncestorPath('/', '/groups/g1/expenses'), isTrue);
      expect(isStrictAncestorPath('/', '/'), isFalse);
    });

    test('ignores query strings on parent and child', () {
      expect(
        isStrictAncestorPath(
          '/scanner/pending?groupId=g1',
          '/scanner/pending/draft1?groupId=g1',
        ),
        isTrue,
      );
      expect(
        isStrictAncestorPath(
          '/scanner/history?package=bank',
          '/scanner/history/log1/rule',
        ),
        isTrue,
      );
    });
  });

  group('privacyPolicyParentPath', () {
    test('settings is the default parent', () {
      expect(
        RoutePaths.privacyPolicyParentPath(Uri.parse('/privacy-policy')),
        RoutePaths.settings,
      );
    });

    test('onboarding query returns connect', () {
      expect(
        RoutePaths.privacyPolicyParentPath(
          Uri.parse(RoutePaths.privacyPolicyFromOnboarding()),
        ),
        RoutePaths.onboardingConnect,
      );
    });
  });

  group('popPushedRouteOrGo', () {
    testWidgets('pops profile back to settings instead of going home', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('Home')),
          GoRoute(path: '/settings', builder: (_, _) => const Text('Settings')),
          GoRoute(
            path: '/profile',
            builder: (context, _) => TextButton(
              onPressed: () => popPushedRouteOrGo(context, '/'),
              child: const Text('Leave account'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      router.push('/profile');
      await tester.pumpAndSettle();
      expect(find.text('Leave account'), findsOneWidget);

      await tester.tap(find.text('Leave account'));
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.path, '/settings');
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Home'), findsNothing);
    });

    testWidgets('goes to fallback when the stack cannot pop', (tester) async {
      final router = GoRouter(
        initialLocation: '/profile',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('Home')),
          GoRoute(
            path: '/profile',
            builder: (context, _) => TextButton(
              onPressed: () => popPushedRouteOrGo(context, '/'),
              child: const Text('Leave account'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));

      await tester.tap(find.text('Leave account'));
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
      expect(find.text('Home'), findsOneWidget);
    });
  });
}
