import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/core/navigation/nav_back.dart';
import 'package:hisab/core/navigation/nav_back_scope.dart';

void main() {
  testWidgets('leading back pops a pushed route', (tester) async {
    final router = GoRouter(
      initialLocation: '/parent',
      routes: [
        GoRoute(path: '/parent', builder: (_, _) => const Text('Parent')),
        GoRoute(
          path: '/child',
          builder: (context, _) => NavBackScope(
            parentPath: '/parent',
            currentPath: '/child',
            child: Scaffold(
              body: TextButton(
                onPressed: () => popOrGo(context, '/parent'),
                child: const Text('Leave child'),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/child');
    await tester.pumpAndSettle();
    expect(find.text('Leave child'), findsOneWidget);

    await tester.tap(find.text('Leave child'));
    await tester.pumpAndSettle();

    expect(router.routerDelegate.currentConfiguration.uri.path, '/parent');
    expect(find.text('Parent'), findsOneWidget);
  });

  testWidgets('system back goes to parent when the stack cannot pop', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/child',
      routes: [
        GoRoute(path: '/parent', builder: (_, _) => const Text('Parent')),
        GoRoute(
          path: '/child',
          builder: (context, _) => NavBackScope(
            parentPath: '/parent',
            currentPath: '/child',
            child: const Scaffold(body: Text('Child')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(find.text('Child'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(router.routerDelegate.currentConfiguration.uri.path, '/parent');
    expect(find.text('Parent'), findsOneWidget);
  });

  testWidgets('onBack override is used instead of popOrGo', (tester) async {
    var called = false;
    final router = GoRouter(
      initialLocation: '/child',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('Home')),
        GoRoute(
          path: '/child',
          builder: (context, _) => NavBackScope(
            parentPath: '/',
            currentPath: '/child',
            onBack: () {
              called = true;
              context.go('/');
            },
            child: const Scaffold(body: Text('Child')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(called, isTrue);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('system back goes to ancestor when nested canPop would no-op', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/parent/child',
      routes: [
        GoRoute(
          path: '/parent',
          builder: (_, _) => const Text('Parent'),
          routes: [
            GoRoute(
              path: 'child',
              builder: (_, _) => const NavBackScope(
                parentPath: '/parent',
                currentPath: '/parent/child',
                child: Scaffold(body: Text('Child')),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(find.text('Child'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(router.routerDelegate.currentConfiguration.uri.path, '/parent');
    expect(find.text('Parent'), findsOneWidget);
  });
}
