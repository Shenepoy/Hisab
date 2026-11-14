import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

/// Compatibility alias for leftover public FOSS imports.
class BorderedListChrome extends SafaehBorderedListChrome {
  const BorderedListChrome({
    super.key,
    required super.child,
    super.onTap,
    super.onLongPress,
    super.margin,
    super.padding,
    super.color,
    super.borderColor,
    super.borderWidth,
    super.clipBehavior,
  });

  static double radiusOf(BuildContext context) =>
      SafaehBorderedListChrome.radiusOf(context);
}
