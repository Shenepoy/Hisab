import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'decorative_route.dart';
import 'nav_back.dart';

/// Seeds browser parent history and intercepts system back with [popOrGo].
///
/// Use around any pushed or nested page that should leave to [parentPath]
/// when [GoRouter.pop] is a no-op after a cold load or reload.
class NavBackScope extends StatefulWidget {
  const NavBackScope({
    super.key,
    required this.parentPath,
    required this.currentPath,
    required this.child,
    this.onBack,
  });

  final String parentPath;
  final String currentPath;
  final Widget child;

  /// When set, system back calls this instead of [popOrGo].
  final VoidCallback? onBack;

  @override
  State<NavBackScope> createState() => _NavBackScopeState();
}

class _NavBackScopeState extends State<NavBackScope> {
  void _leave() {
    if (widget.onBack != null) {
      widget.onBack!();
      return;
    }
    popOrGo(context, widget.parentPath);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      seedParentHistoryForBrowserBack(
        context: context,
        parentPath: widget.parentPath,
        currentPath: widget.currentPath,
      );
    });
  }

  /// Match [popOrGo]: never let the framework pop a nested match whose
  /// fallback is an ancestor. After reload GoRouter often reports [canPop]
  /// while [pop] stays on the page.
  bool _allowFrameworkPop() {
    if (widget.onBack != null) return false;
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      final current = goRouterVisiblePath(router);
      if (current.isNotEmpty &&
          isStrictAncestorPath(widget.parentPath, current)) {
        return false;
      }
    }
    return routerCanPop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowFrameworkPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: widget.child,
    );
  }
}

/// App-bar leading that uses the same leave path as [NavBackScope].
class NavBackButton extends StatelessWidget {
  const NavBackButton({super.key, required this.parentPath, this.onPressed});

  final String parentPath;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: onPressed ?? () => popOrGo(context, parentPath),
    );
  }
}
