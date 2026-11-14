import 'package:easy_localization/easy_localization.dart';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/layout_breakpoints.dart';
import '../../../core/layout/responsive_sheet.dart';
import '../../../core/widgets/sheet_helpers.dart';

const _wheelOnlyPickers = <ColorPickerType, bool>{
  ColorPickerType.primary: false,
  ColorPickerType.accent: false,
  ColorPickerType.bw: false,
  ColorPickerType.both: false,
  ColorPickerType.custom: false,
  ColorPickerType.wheel: true,
};

/// Wheel color picker hosted by [showResponsiveSheet].
///
/// Returns the selected color, or null if dismissed.
Future<Color?> showThemeColorPickerSheet(
  BuildContext context, {
  required Color initial,
}) {
  var current = initial;
  final isTablet = LayoutBreakpoints.isTabletOrWider(context);
  return showResponsiveSheet<Color>(
    context: context,
    title: 'pick_custom_theme_color'.tr(),
    maxHeight: MediaQuery.sizeOf(context).height * 0.85,
    isScrollControlled: true,
    centerInFullViewport: false,
    child: Builder(
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => buildSheetShell(
          ctx,
          title: 'pick_custom_theme_color'.tr(),
          showTitleInBody: false,
          body: ColorPicker(
            color: current,
            onColorChanged: (color) => setSheetState(() => current = color),
            pickersEnabled: _wheelOnlyPickers,
            padding: EdgeInsets.zero,
            actionButtons: const ColorPickerActionButtons(
              dialogActionButtons: false,
            ),
          ),
          actions: [
            if (!isTablet)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('cancel'.tr()),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, current),
              child: Text('done'.tr()),
            ),
          ],
        ),
      ),
    ),
  );
}
