import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/anchored_dropdown_chip.dart';

void main() {
  testWidgets('dropdown menu matches the Hisab trigger width', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnchoredDropdownChip<int>(
              key: const ValueKey('dropdown'),
              icon: Icons.filter_alt_outlined,
              label: 'A long trigger label',
              selected: 1,
              options: const [
                AnchoredDropdownOption(value: 1, label: 'One'),
                AnchoredDropdownOption(value: 2, label: 'Two'),
              ],
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final trigger = find.byKey(const ValueKey('dropdown'));
    final triggerWidth = tester.getSize(trigger).width;

    await tester.tap(find.text('A long trigger label'));
    await tester.pumpAndSettle();

    final menuItem = find.byType(MenuItemButton).first;
    final menu = find
        .ancestor(of: menuItem, matching: find.byType(Material))
        .first;
    expect(tester.getSize(menu).width, closeTo(triggerWidth, 0.01));
  });
}
