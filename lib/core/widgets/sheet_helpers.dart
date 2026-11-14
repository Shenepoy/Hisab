import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

import '../constants/confirmation_durations.dart';
import '../layout/responsive_sheet.dart';
import 'sheet_option_tile.dart';

/// One row for [showOptionPickerSheet].
typedef SheetPickerOption<T> = SafaehTileOption<T>;

/// One row for [showActionSheet].
typedef SheetAction<T> = SafaehAction<T>;

SafaehTitleBuilder _userTitle(String title) =>
    (ctx, style) => SafaehUserText(
      title,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

/// Simple single-select option sheet using [SheetOptionTile]s.
Future<T?> showOptionPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<SheetPickerOption<T>> options,
  T? selected,
  bool centerInFullViewport = true,
  Widget? header,
  ValueChanged<T>? onSelected,
}) {
  var current = selected;
  final trailingByValue = {
    for (final option in options) option.value: option.trailing,
  };
  return showResponsiveSheet<T>(
    context: context,
    title: title,
    titleBuilder: _userTitle(title),
    maxHeight: MediaQuery.of(context).size.height * 0.75,
    isScrollControlled: true,
    centerInFullViewport: centerInFullViewport,
    child: StatefulBuilder(
      builder: (context, setSheetState) => SafaehTilePickerBody<T>(
        title: title,
        titleBuilder: _userTitle(title),
        showTitleInBody: false,
        header: header,
        selected: current,
        options: options,
        onSelected: onSelected == null
            ? null
            : (value) {
                setSheetState(() => current = value);
                onSelected(value);
              },
        tileBuilder: (ctx, opt, isSelected) => SheetOptionTile(
          title: opt.label,
          subtitle: opt.subtitle,
          leading: opt.leading,
          trailing: trailingByValue[opt.value],
          enabled: opt.enabled,
          selected: isSelected,
          onTap: null,
        ),
      ),
    ),
  );
}

/// Simple action menu that returns the selected action value.
Future<T?> showActionSheet<T>(
  BuildContext context, {
  required String title,
  required List<SheetAction<T>> actions,
  bool centerInFullViewport = true,
  Widget? header,
}) {
  return showResponsiveSheet<T>(
    context: context,
    title: title,
    titleBuilder: _userTitle(title),
    maxHeight: MediaQuery.sizeOf(context).height * 0.75,
    centerInFullViewport: centerInFullViewport,
    child: SafaehActionSheetBody<T>(
      header: header,
      actions: actions,
      tileBuilder: (sheetContext, action) => SheetOptionTile(
        title: action.label,
        subtitle: action.subtitle,
        leading: action.leading,
        trailing: action.trailing,
        selected: action.selected,
        destructive: action.destructive,
        enabled: action.enabled,
        onTap: null,
      ),
    ),
  );
}

/// Multi-select option sheet. Changes are staged until Done is pressed.
Future<List<T>?> showMultiOptionPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<SheetPickerOption<T>> options,
  Iterable<T> selected = const [],
  String? confirmLabel,
  String? cancelLabel,
  bool centerInFullViewport = true,
  Widget? header,
}) {
  return showResponsiveSheet<List<T>>(
    context: context,
    title: title,
    titleBuilder: _userTitle(title),
    maxHeight: MediaQuery.sizeOf(context).height * 0.75,
    centerInFullViewport: centerInFullViewport,
    child: SafaehTilePickerBody<T>(
      title: title,
      titleBuilder: _userTitle(title),
      showTitleInBody: false,
      header: header,
      options: options,
      selectedValues: selected,
      multiSelect: true,
      confirmLabel: confirmLabel ?? 'done'.tr(),
      tileBuilder: (ctx, opt, isSelected) => SheetOptionTile(
        title: opt.label,
        subtitle: opt.subtitle,
        leading: opt.leading,
        trailing: opt.trailing,
        enabled: opt.enabled,
        selected: isSelected,
        onTap: null,
      ),
    ),
  );
}

/// Builds the shared sheet layout: optional title (in body), body, and action row.
Widget buildSheetShell(
  BuildContext ctx, {
  required String title,
  required Widget body,
  required List<Widget> actions,
  bool showTitleInBody = true,
}) {
  return buildSafaehSheetShell(
    body: body,
    actions: actions,
    showTitleInBody: showTitleInBody,
    title: SafaehUserText(
      title,
      style: Theme.of(ctx).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

/// Shared inset surface for explanatory copy and compact form controls.
class SheetContentPanel extends StatelessWidget {
  const SheetContentPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return SafaehContentPanel(
      padding: padding,
      margin: margin,
      decoration: SafaehAccentSurfaces.flatPanel(Theme.of(context).colorScheme),
      child: child,
    );
  }
}

/// Informational modal. Pass [primaryLabel] only when it commits an action
/// (open settings, install). Dismiss is barrier / drag — no Cancel or Done.
Future<bool?> showInfoSheet(
  BuildContext context, {
  required String title,
  required String content,
  String? primaryLabel,
  String? secondaryLabel,
  bool showSecondaryAction = false,
  bool centerInFullViewport = true,
}) {
  return showResponsiveSheet<bool>(
    context: context,
    title: title,
    titleBuilder: _userTitle(title),
    maxHeight: MediaQuery.sizeOf(context).height * 0.75,
    centerInFullViewport: centerInFullViewport,
    child: SafaehInfoSheet(
      title: title,
      content: content,
      primaryLabel: primaryLabel,
      secondaryLabel: secondaryLabel,
      showSecondaryAction: showSecondaryAction,
      titleBuilder: _userTitle(title),
      contentBuilder: (ctx, style) => SafaehUserText(content, style: style),
    ),
  );
}

/// Shows a confirmation sheet in the same style as the language picker.
/// Returns true if confirmed, false if cancelled, null if dismissed.
Future<bool?> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String content,
  required String confirmLabel,
  String? cancelLabel,
  bool isDestructive = false,
  bool timedDestructive = true,
  bool centerInFullViewport = true,
}) {
  if (isDestructive && timedDestructive) {
    return showTimedConfirmSheet(
      context,
      title: title,
      content: content,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      isDestructive: true,
      centerInFullViewport: centerInFullViewport,
    );
  }
  return showResponsiveSheet<bool>(
    context: context,
    title: title,
    titleBuilder: _userTitle(title),
    maxHeight: MediaQuery.of(context).size.height * 0.75,
    isScrollControlled: true,
    centerInFullViewport: centerInFullViewport,
    child: SafaehConfirmSheet(
      title: title,
      content: content,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel ?? 'cancel'.tr(),
      isDestructive: isDestructive,
      showTitleInBody: false,
      titleBuilder: _userTitle(title),
      contentBuilder: (ctx, style) => SafaehUserText(content, style: style),
    ),
  );
}

/// Shows a confirmation sheet whose action is unavailable for a short delay.
Future<bool?> showTimedConfirmSheet(
  BuildContext context, {
  required String title,
  required String content,
  required String confirmLabel,
  String? cancelLabel,
  bool isDestructive = false,
  int seconds = destructiveConfirmationSeconds,
  bool centerInFullViewport = true,
  Widget? details,
}) {
  return showResponsiveSheet<bool>(
    context: context,
    title: title,
    titleBuilder: _userTitle(title),
    maxHeight: MediaQuery.of(context).size.height * 0.75,
    isScrollControlled: true,
    centerInFullViewport: centerInFullViewport,
    child: TimedConfirmSheetContent(
      title: title,
      content: content,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      seconds: seconds,
      isDestructive: isDestructive,
      details: details,
    ),
  );
}

/// Body used by [showTimedConfirmSheet]. Host-owned copy on the countdown.
class TimedConfirmSheetContent extends StatelessWidget {
  const TimedConfirmSheetContent({
    super.key,
    required this.title,
    required this.content,
    required this.confirmLabel,
    this.cancelLabel,
    this.seconds = destructiveConfirmationSeconds,
    this.isDestructive = false,
    this.details,
    this.onConfirm,
    this.onCancel,
  });

  final String title;
  final String content;
  final String confirmLabel;
  final String? cancelLabel;
  final int seconds;
  final bool isDestructive;
  final Widget? details;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return SafaehTimedConfirmSheet(
      title: title,
      content: content,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel ?? 'cancel'.tr(),
      seconds: seconds,
      isDestructive: isDestructive,
      details: details,
      onConfirm: onConfirm,
      onCancel: onCancel,
      titleBuilder: _userTitle(title),
      contentBuilder: (ctx, style) => SafaehUserText(content, style: style),
      statusLabel: (remaining) => remaining <= 0
          ? 'delete_confirm_ready'.tr()
          : 'delete_confirm_countdown'.tr(namedArgs: {'seconds': '$remaining'}),
    );
  }
}

/// Shows a text input sheet in the same style as the language picker.
Future<String?> showTextInputSheet(
  BuildContext context, {
  required String title,
  String? hint,
  String initialValue = '',
  int maxLines = 1,
  int? maxLength,
  bool obscureText = false,
  bool centerInFullViewport = true,
}) {
  return showResponsiveSheet<String?>(
    context: context,
    title: title,
    titleBuilder: _userTitle(title),
    maxHeight: MediaQuery.of(context).size.height * 0.5,
    isScrollControlled: true,
    centerInFullViewport: centerInFullViewport,
    child: SafaehTextInputSheet(
      title: title,
      doneLabel: 'done'.tr(),
      hint: hint,
      initialValue: initialValue,
      maxLines: maxLines,
      maxLength: maxLength,
      obscureText: obscureText,
      showTitleInBody: false,
      titleBuilder: _userTitle(title),
    ),
  );
}
