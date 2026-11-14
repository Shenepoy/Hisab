import 'package:material_ui/material_ui.dart';

/// Central breakpoints and helpers for responsive layout (web desktop, tablet).
/// Use width-based checks only; mobile layout is unchanged below [breakpointTablet].
class LayoutBreakpoints {
  LayoutBreakpoints._();

  /// Width at which to show tablet layouts (temporary shell drawer, constrained content).
  static const double breakpointTablet = 600.0;

  /// Width for larger desktop layout (permanent sidenav, wider content cap).
  static const double breakpointDesktop = 840.0;

  /// Max content width when on tablet-sized or wider screens.
  static const double contentMaxWidthTablet = 600.0;

  /// Max content width when on desktop-sized or wider screens.
  static const double contentMaxWidthDesktop = 720.0;

  /// Max width for responsive sheets shown as dialogs on wide screens.
  static const double sheetDialogMaxWidth = 560.0;

  /// Width of the permanent shell sidenav on desktop (MUI-style drawer width).
  static const double shellNavWidth = 240.0;

  /// Collapsed (icons-only) permanent sidenav width on desktop.
  static const double shellNavWidthCompact = 72.0;

  /// Duration for shell sidenav width morph (mid↔desktop, expand/collapse).
  static const Duration shellNavMorphDuration = Duration(milliseconds: 280);

  /// True when width >= [breakpointTablet] (tablet layouts, sheet-as-dialog, etc.).
  static bool isTabletOrWider(BuildContext context) {
    return MediaQuery.sizeOf(context).width >= breakpointTablet;
  }

  /// True when width >= [breakpointDesktop] (permanent sidenav).
  static bool isDesktopOrWider(BuildContext context) {
    return MediaQuery.sizeOf(context).width >= breakpointDesktop;
  }

  /// Tablet band between mobile and desktop: hamburger + temporary drawer.
  static bool isMidBand(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= breakpointTablet && w < breakpointDesktop;
  }

  /// Returns the max content width to use for the current context.
  static double contentMaxWidth(BuildContext context) {
    return MediaQuery.sizeOf(context).width >= breakpointDesktop
        ? contentMaxWidthDesktop
        : contentMaxWidthTablet;
  }
}
