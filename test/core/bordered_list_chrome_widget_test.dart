import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/bordered_list_chrome.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('BorderedListChrome taps child', (tester) async {
    var taps = 0;
    await pumpApp(
      tester,
      child: BorderedListChrome(onTap: () => taps++, child: const Text('row')),
    );
    await tester.tap(find.text('row'));
    expect(taps, 1);
  });
}
