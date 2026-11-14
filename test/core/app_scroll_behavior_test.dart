import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/theme/app_scroll_behavior.dart';

void main() {
  testWidgets('keeps Material edge stretch while allowing mouse drags', (
    tester,
  ) async {
    const behavior = AppScrollBehavior();

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android, useMaterial3: true),
        home: Builder(
          builder: (context) => behavior.buildOverscrollIndicator(
            context,
            const SizedBox(),
            const ScrollableDetails.horizontal(),
          ),
        ),
      ),
    );

    expect(find.byType(StretchingOverscrollIndicator), findsOneWidget);
    expect(behavior.dragDevices, contains(PointerDeviceKind.mouse));
  });
}
