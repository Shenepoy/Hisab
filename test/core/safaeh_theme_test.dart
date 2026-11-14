import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/theme/safaeh_theme.dart';
import 'package:safaeh/safaeh.dart';

void main() {
  test('Hisab glass preserves legacy dark and light theme behavior', () {
    expect(hisabFloatingAppearance.style, SafaehFloatingSurfaceStyle.glass);
    expect(
      hisabFloatingAppearance.tintColor,
      isNull,
      reason: 'dark mode must resolve the glass tint from the active theme',
    );
  });
}
