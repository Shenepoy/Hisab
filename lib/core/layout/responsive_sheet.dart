import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:safaeh/safaeh.dart';

import '../debug/debug_billing.dart';
import '../motion/app_motion.dart';
import '../navigation/shell_drawer_scope.dart';
import '../platform/ui_perf.dart';
import '../theme/safaeh_theme.dart';

export 'package:safaeh/safaeh.dart'
    show kSheetContentPadding, showSafaeh, SafaehTitleBuilder, SafaehTransition;

void _prepareShellForModal(BuildContext context) {
  // Mid-band temporary drawer must not sit under / animate beneath a dialog.
  ShellDrawerScope.close(context);
}

/// Resolves the surface used by modal sheets and dialogs.
///
/// The override is intentionally read without listening: the appearance is
/// fixed when the route opens, and the debug menu can reopen the route to
/// compare treatments without rebuilding an active modal.
SafaehFloatingAppearance resolvedSheetAppearance(BuildContext context) {
  SheetSurfacePreset? override;
  try {
    override = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(debugSheetSurfaceProvider);
  } catch (_) {
    // Keep standalone widget tests and non-Riverpod callers on the production
    // default.
  }
  return override == null
      ? hisabSheetAppearance
      : sheetAppearanceForPreset(context, override);
}

/// Shows [child] as an adaptive modal: centered dialog on tablet+ and a bottom
/// sheet on narrow screens. Hosted by `package:safaeh`.
///
/// Wide dialogs are always centered in the full viewport. The shell sidenav
/// must not shift them — rail offset made floating sheets look off-center
/// whenever the nav was open.
Future<T?> showResponsiveSheet<T>({
  required BuildContext context,
  required Widget child,
  String? title,
  SafaehTitleBuilder? titleBuilder,
  Widget? tabletTopBarAction,
  double? maxWidth,
  double? maxHeight,

  /// Unused. Sheets are always content-sized. Kept for existing call sites.
  bool isScrollControlled = true,
  bool useSafeArea = true,
  bool showDragHandle = true,
  bool enableDrag = true,
  ShapeBorder? sheetShape,
  bool barrierDismissible = true,
  Color? barrierColor,

  /// Unused. Dialogs always center in the full viewport. Kept for call sites.
  bool centerInFullViewport = true,
  SafaehPhoneSheetPlacement phonePlacement = SafaehPhoneSheetPlacement.bottom,
  EdgeInsetsGeometry? contentPadding,
  double? tabletBreakpoint,
  double? dialogMaxWidth,
  bool paintPhoneTitle = true,
  bool showHeaderDivider = true,
  bool pinTopOnSizeChange = false,
}) {
  final appearance = resolvedSheetAppearance(context);
  _prepareShellForModal(context);

  return showSafaeh<T>(
    context: context,
    child: child,
    title: title,
    titleBuilder:
        titleBuilder ??
        (title == null || title.isEmpty
            ? null
            : (ctx, style) => SafaehUserText(
                title,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              )),
    tabletTopBarAction: tabletTopBarAction,
    maxWidth: maxWidth,
    maxHeight: maxHeight,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    enableDrag: enableDrag,
    sheetShape: sheetShape,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    phonePlacement: phonePlacement,
    contentPadding: contentPadding,
    tabletBreakpoint: tabletBreakpoint,
    dialogMaxWidth: dialogMaxWidth,
    paintPhoneTitle: paintPhoneTitle,
    showHeaderDivider: showHeaderDivider,
    pinTopOnSizeChange: pinTopOnSizeChange,
    floatingAppearance: appearance,
    // Never offset for the shell rail — keep floating sheets viewport-centered.
    railWidthOf: null,
    fadeScale: ({required animation, required child}) =>
        AppMotion.buildFadeScaleTransition(animation: animation, child: child),
    // Safaeh 1.1.1 owns the Android slide without a fade over the glass blur.
    slideUp: UiPerf.isNativeAndroid
        ? null
        : ({required animation, required child}) =>
              AppMotion.buildSlideUpTransition(
                animation: animation,
                child: child,
              ),
  );
}

/// Shows a dialog centered in the full viewport (shell rail does not shift it).
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,

  /// Unused. Dialogs always center in the full viewport. Kept for call sites.
  bool centerInFullViewport = true,
  bool fadeScale = true,
}) {
  final appearance = resolvedSheetAppearance(context);
  _prepareShellForModal(context);

  return showSafaehDialog<T>(
    context: context,
    builder: builder,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    fadeScale: fadeScale,
    floatingAppearance: appearance,
    motion: AppMotion.modal,
    enterCurve: AppMotion.enterCurve,
    railWidthOf: null,
    transition: fadeScale
        ? ({required animation, required child}) =>
              AppMotion.buildFadeScaleTransition(
                animation: animation,
                child: child,
              )
        : ({required animation, required child}) =>
              AppMotion.buildFadeTransition(animation: animation, child: child),
  );
}
