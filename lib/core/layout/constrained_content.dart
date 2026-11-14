import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

/// Compatibility wrapper over [SafaehContentBand.railAware].
///
/// Public FOSS still imports this name. Overlay call sites use Safaeh
/// directly.
class ConstrainedContent extends StatelessWidget {
  const ConstrainedContent({
    super.key,
    required this.child,
    this.aside,
    this.asideMinGutter = 176,
    this.asideWidth = 200,
  });

  final Widget child;
  final Widget? aside;
  final double asideMinGutter;
  final double asideWidth;

  @override
  Widget build(BuildContext context) {
    return SafaehContentBand(
      railAware: true,
      aside: aside,
      asideMinGutter: asideMinGutter,
      asideWidth: asideWidth,
      child: child,
    );
  }
}
