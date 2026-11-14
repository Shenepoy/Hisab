import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/map/expense_map_preview.dart';
import 'package:hisab/core/widgets/map/hisab_map_config.dart';
import 'package:hisab/core/widgets/map/hisab_static_map_image.dart';
import 'package:hisab/domain/expense_location.dart';

void main() {
  const location = ExpenseLocation(latitude: 24.7136, longitude: 46.6753);

  setUp(HisabMapConfig.reset);
  tearDown(HisabMapConfig.reset);

  Future<void> pumpPreview(WidgetTester tester) {
    return tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: ExpenseMapPreview(location: location),
          ),
        ),
      ),
    );
  }

  testWidgets('uses a live FlutterMap when no static preview is configured', (
    tester,
  ) async {
    await pumpPreview(tester);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(HisabStaticMapImage), findsNothing);
  });

  testWidgets('uses a static image when a preview template is configured', (
    tester,
  ) async {
    HisabMapConfig.activate(
      tileUrlTemplate:
          'https://example.test/map-tiles?kind=tile&z={z}&x={x}&y={y}',
      staticMapUrlTemplate: 'https://example.test/map-tiles?kind=static&lat={lat}&lon={lon}&zoom={zoom}&w={w}&h={h}',
      requestHeaders: const {'apikey': 'anon'},
    );

    await pumpPreview(tester);
    expect(find.byType(HisabStaticMapImage), findsOneWidget);
  });
}
