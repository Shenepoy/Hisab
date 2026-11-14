import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/meta_chip.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('MetaChip renders label and icon', (tester) async {
    await pumpApp(
      tester,
      child: const MetaChip(icon: Icons.group_outlined, label: 'Family'),
    );
    expect(find.text('Family'), findsOneWidget);
    expect(find.byIcon(Icons.group_outlined), findsOneWidget);
  });
}
