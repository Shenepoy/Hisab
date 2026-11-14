import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safaeh/safaeh.dart';

void main() {
  testWidgets(
    'SafaehContentAlignedFabLocation.of equal across rebuilds with same metrics',
    (tester) async {
      FloatingActionButtonLocation? first;
      FloatingActionButtonLocation? second;

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(size: Size(1200, 800)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox.shrink(),
          ),
        ),
      );

      final context = tester.element(find.byType(SizedBox));
      first = SafaehContentAlignedFabLocation.of(
        context,
        contentAreaWidth: 960,
      );
      second = SafaehContentAlignedFabLocation.of(
        context,
        contentAreaWidth: 960,
      );

      expect(first, isA<SafaehContentAlignedFabLocation>());
      expect(identical(first, second), isFalse);
      expect(first, equals(second));
      expect(first.hashCode, second.hashCode);
    },
  );

  testWidgets(
    'SafaehContentAlignedFabLocation.of differs when content band changes',
    (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(size: Size(1200, 800)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox.shrink(),
          ),
        ),
      );

      final context = tester.element(find.byType(SizedBox));
      // Both widths leave enough end gutter for content-aligned placement,
      // but produce different leftOffset / band metrics.
      final a = SafaehContentAlignedFabLocation.of(
        context,
        contentAreaWidth: 960,
      );
      final b = SafaehContentAlignedFabLocation.of(
        context,
        contentAreaWidth: 1000,
      );

      expect(a, isA<SafaehContentAlignedFabLocation>());
      expect(b, isA<SafaehContentAlignedFabLocation>());
      expect(a, isNot(equals(b)));
    },
  );

  testWidgets(
    'SafaehContentAlignedFabLocation.of reuses endFloat on narrow screens',
    (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(size: Size(390, 844)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox.shrink(),
          ),
        ),
      );

      final context = tester.element(find.byType(SizedBox));
      final a = SafaehContentAlignedFabLocation.of(
        context,
        contentAreaWidth: 390,
      );
      final b = SafaehContentAlignedFabLocation.of(
        context,
        contentAreaWidth: 390,
      );

      expect(a, FloatingActionButtonLocation.endFloat);
      expect(identical(a, b), isTrue);
    },
  );

  test(
    'SafaehLayoutFollowingFabAnimator skips relocation scale and rotation',
    () {
      const animator = SafaehLayoutFollowingFabAnimator();
      const progress = AlwaysStoppedAnimation<double>(0.5);

      expect(
        animator.getOffset(
          begin: const Offset(10, 20),
          end: const Offset(30, 40),
          progress: progress.value,
        ),
        const Offset(30, 40),
      );
      expect(animator.getScaleAnimation(parent: progress).value, 1);
      expect(animator.getRotationAnimation(parent: progress).value, 1);
    },
  );
}
