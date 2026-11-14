import 'package:safaeh/safaeh.dart';

/// Compatibility alias for leftover public FOSS imports.
class UserText extends SafaehUserText {
  const UserText(
    super.data, {
    super.key,
    super.style,
    super.maxLines,
    super.overflow,
    super.textAlign,
    super.softWrap,
    super.textWidthBasis,
    super.strutStyle,
    super.semanticsLabel,
    super.maxGraphemes,
  });
}
