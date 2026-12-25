import 'package:material_ui/material_ui.dart';

/// The Hisab app mark.
///
/// Onboarding and other local surfaces use the bundled app mark with their
/// own rounding. Keeping the radius proportional here means the mark reads the
/// same whether it is 40px in a sheet header or 76px on the welcome screen.
class AppBrandMark extends StatelessWidget {
  const AppBrandMark({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.26),
      child: ColoredBox(
        color: const Color(0xFFF8F1DF),
        child: SizedBox.square(
          dimension: size,
          child: Padding(
            padding: EdgeInsets.all(size * 0.06),
            child: Image.asset('assets/Hisab.png', excludeFromSemantics: true),
          ),
        ),
      ),
    );
  }
}
