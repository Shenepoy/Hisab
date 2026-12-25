import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/hisab_logo_loader.dart';
import 'package:hisab/features/expenses/widgets/expense_form_photos_section.dart';

import '../widget_test_helpers.dart';

void main() {
  testWidgets(
    'an in-progress receipt scan marks its thumbnail and can be stopped',
    (tester) async {
      var stops = 0;
      Future<void> show(int? index) async {
        await pumpApp(
          tester,
          pumpAndSettle: false,
          child: ExpenseFormPhotosSection(
            images: const [(bytes: null, url: null), (bytes: null, url: null)],
            scanningImageIndex: index,
            scanEnabled: true,
            onAddPhoto: () {},
            onScanReceipt: () {},
            onStopScan: () => stops++,
            onOpenGallery: (_) {},
            onRemoveAt: (_) {},
          ),
        );
        await tester.pump();
      }

      final scans = find.byWidgetPredicate(
        (w) =>
            w is HisabLogoLoader && w.motion == HisabLoaderMotion.receiptFeed,
      );
      await show(null);
      expect(scans, findsNothing);
      await show(-1);
      expect(scans, findsOneWidget);
      await show(1);
      expect(scans, findsNWidgets(2));
      await tester.tap(find.text('receipt_scan_stop'.tr()));
      expect(stops, 1);
      await show(null);
      expect(scans, findsNothing);
    },
  );
}
