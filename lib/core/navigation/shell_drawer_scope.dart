import 'package:material_ui/material_ui.dart';

/// Exposes the shell drawer API (and menu focus node) to nested page scaffolds.
///
/// Home/settings own their own [Scaffold], so [Scaffold.of] from a page cannot
/// open the shell drawer. Wrap the shell body with this scope instead.
class ShellDrawerScope extends InheritedWidget {
  const ShellDrawerScope({
    super.key,
    required this.openDrawer,
    required this.closeDrawer,
    required this.showMenuButton,
    this.menuButtonFocusNode,
    required super.child,
  });

  final VoidCallback openDrawer;
  final VoidCallback closeDrawer;

  /// True when the shell uses a temporary drawer (mid, or desktop unpinned).
  final bool showMenuButton;

  /// Focus returns here when the temporary drawer closes.
  final FocusNode? menuButtonFocusNode;

  static ShellDrawerScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ShellDrawerScope>();
  }

  /// Reads the scope without registering a dependency (safe from modal hosts).
  static ShellDrawerScope? maybeOfPassive(BuildContext context) {
    return context.getInheritedWidgetOfExactType<ShellDrawerScope>();
  }

  static void open(BuildContext context) {
    maybeOf(context)?.openDrawer();
  }

  /// Closes the mid-band temporary drawer without depending on this scope.
  static void close(BuildContext context) {
    maybeOfPassive(context)?.closeDrawer();
  }

  @override
  bool updateShouldNotify(ShellDrawerScope oldWidget) {
    return openDrawer != oldWidget.openDrawer ||
        closeDrawer != oldWidget.closeDrawer ||
        showMenuButton != oldWidget.showMenuButton ||
        menuButtonFocusNode != oldWidget.menuButtonFocusNode;
  }
}
