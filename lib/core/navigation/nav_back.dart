import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';

import 'decorative_route.dart';

/// Root dispatcher used by the app's Router.
///
/// GoRouter can throw asynchronously from its shell-navigator lookup while a
/// route is being mounted or replaced. Android back is delivered through this
/// callback boundary, so contain that transient failure here instead of
/// allowing it to become an uncaught framework error or close the activity.
class HisabBackButtonDispatcher extends RootBackButtonDispatcher {
  @override
  Future<bool> invokeCallback(Future<bool> defaultValue) async {
    try {
      return await super.invokeCallback(defaultValue);
    } catch (error, stackTrace) {
      Log.warning(
        'Router back dispatch failed; consuming transient back press',
        error: error,
        stackTrace: stackTrace,
      );
      return true;
    }
  }
}

/// Returns true when [ancestor] is a strict path prefix of [path].
///
/// Used so back from nested routes (e.g. expense under group expenses) can
/// [GoRouter.go] to the parent even when [canPop] is true but [pop] no-ops
/// after a cold load / reload of the nested match stack.
bool isStrictAncestorPath(String ancestor, String path) {
  final ancestorPath = _pathOnly(ancestor);
  final childPath = _pathOnly(path);
  if (ancestorPath.isEmpty || childPath.isEmpty || ancestorPath == childPath) {
    return false;
  }
  if (ancestorPath == '/') {
    return childPath.startsWith('/') && childPath != '/';
  }
  final normalized = ancestorPath.endsWith('/')
      ? ancestorPath.substring(0, ancestorPath.length - 1)
      : ancestorPath;
  return childPath.startsWith('$normalized/');
}

String _pathOnly(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null || uri.path.isEmpty) return value;
  return uri.path;
}

/// Whether the route stack can pop (GoRouter when present, else Navigator).
///
/// Prefer this over [GoRouterHelper.canPop], which throws when no GoRouter is
/// in the tree (common in widget tests that use plain [MaterialApp]).
bool routerCanPop(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router != null) return router.canPop();
  return Navigator.of(context).canPop();
}

/// Pops when there is a real stack entry; otherwise [context.go] to [fallbackPath].
///
/// Prefer [context.go] when [fallbackPath] is an ancestor of the current route.
/// Expense detail is a nested child of `/groups/:id/expenses`, so after reload
/// GoRouter often reports [canPop] == true while [pop] does not leave the page.
void popOrGo(BuildContext context, String fallbackPath) {
  if (fallbackPath.isEmpty) return;
  final router = GoRouter.maybeOf(context);
  final currentPath = router != null ? goRouterVisiblePath(router) : '';

  if (router != null &&
      currentPath.isNotEmpty &&
      isStrictAncestorPath(fallbackPath, currentPath)) {
    context.go(fallbackPath);
    return;
  }

  if (routerCanPop(context)) {
    if (router != null) {
      context.pop();
    } else {
      Navigator.of(context).pop();
    }
  } else if (router != null && currentPath != fallbackPath) {
    context.go(fallbackPath);
  }
}

/// Pops a pushed route when the stack has an entry; otherwise [context.go].
///
/// Unlike [popOrGo], this never treats `/` as a nested ancestor. Account is
/// pushed on Settings, so back must pop — [popOrGo] with [RoutePaths.home]
/// would [GoRouter.go] `/` and desync the web hash, hiding shell chrome.
void popPushedRouteOrGo(BuildContext context, String fallbackPath) {
  if (fallbackPath.isEmpty) return;
  if (routerCanPop(context)) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      context.pop();
    } else {
      Navigator.of(context).pop();
    }
    return;
  }
  final router = GoRouter.maybeOf(context);
  if (router == null) return;
  if (goRouterVisiblePath(router) != fallbackPath) {
    context.go(fallbackPath);
  }
}

/// On web cold start / reload of a nested route, insert [parentPath] under the
/// current history entry so the browser back button returns to the parent
/// instead of leaving the app.
///
/// Skips when the top match is an imperative [context.push] (history already
/// has the previous page). Nested declarative matches still report
/// [canPop]==true after reload, so we must not key off [canPop] alone.
void seedParentHistoryForBrowserBack({
  required BuildContext context,
  required String parentPath,
  required String currentPath,
}) {
  if (!kIsWeb) return;
  if (parentPath.isEmpty || currentPath.isEmpty || parentPath == currentPath) {
    return;
  }
  final router = GoRouter.maybeOf(context);
  if (router != null && _hasImperativeTopMatch(router)) {
    return;
  }
  // Avoid double-seeding on rebuilds.
  if (webVisibleAppRoutePath() == currentPath &&
      _seededCurrentPaths.contains(currentPath)) {
    return;
  }
  seedParentBrowserHistory(parentPath: parentPath, currentPath: currentPath);
  _seededCurrentPaths.add(currentPath);
}

bool _hasImperativeTopMatch(GoRouter router) {
  final configuration = router.routerDelegate.currentConfiguration;
  if (configuration.isEmpty) return false;
  RouteMatchBase route = configuration.matches.last;
  while (route is ShellRouteMatch && route.matches.isNotEmpty) {
    route = route.matches.last;
  }
  return route is ImperativeRouteMatch;
}

final Set<String> _seededCurrentPaths = <String>{};
