import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/kpi_card.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('KpiCard shows label and value', (tester) async {
    await pumpApp(
      tester,
      child: const KpiCard(label: 'Total', value: '12.00'),
    );
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('12.00'), findsOneWidget);
  });
}
