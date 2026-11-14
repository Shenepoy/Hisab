import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/empty_state.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('EmptyState shows title and optional action', (tester) async {
    var tapped = false;
    await pumpApp(
      tester,
      child: EmptyState(
        icon: Icons.inbox_outlined,
        title: 'Nothing here',
        subtitle: 'Add one',
        actionLabel: 'Create',
        onAction: () => tapped = true,
      ),
    );
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Add one'), findsOneWidget);
    await tester.tap(find.text('Create'));
    expect(tapped, isTrue);
  });
}
