import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

/// Compatibility wrapper over [SafaehContentAlignedFabLocation.of].
class ContentAlignedFabLocation extends SafaehContentAlignedFabLocation {
  ContentAlignedFabLocation({
    required super.leftOffset,
    required super.bandWidth,
    required super.textDirection,
  });

  static FloatingActionButtonLocation of(
    BuildContext context, {
    required double contentAreaWidth,
    FloatingActionButtonLocation narrowFallback =
        FloatingActionButtonLocation.endFloat,
  }) {
    return SafaehContentAlignedFabLocation.of(
      context,
      contentAreaWidth: contentAreaWidth,
      narrowFallback: narrowFallback,
    );
  }
}
