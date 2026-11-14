import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/field_span.dart';
import 'package:hisab/features/transaction_scanner/widgets/notification_annotator.dart';

void main() {
  testWidgets('isolates mixed-direction notification tokens', (tester) async {
    const body = 'تم خصم 150.00 ر.س لدى كريم في الرياض';
    final spans = [
      FieldSpan(
        role: FieldRole.amount,
        start: body.indexOf('150.00'),
        end: body.indexOf('150.00') + '150.00'.length,
      ),
      FieldSpan(
        role: FieldRole.currency,
        start: body.indexOf('ر.س'),
        end: body.indexOf('ر.س') + 'ر.س'.length,
      ),
      FieldSpan(
        role: FieldRole.merchant,
        start: body.indexOf('كريم'),
        end: body.indexOf('كريم') + 'كريم'.length,
      ),
      FieldSpan(
        role: FieldRole.place,
        start: body.indexOf('الرياض'),
        end: body.indexOf('الرياض') + 'الرياض'.length,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.ltr,
          child: Scaffold(
            body: NotificationAnnotator(
              title: 'Sample notification',
              body: body,
              spans: spans,
              onSpansChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final amount = tester.widget<Text>(find.text('150.00'));
    final currency = tester.widget<Text>(find.text('ر.س'));
    final merchant = tester.widget<Text>(find.text('كريم'));
    final amountRect = tester.getRect(find.text('150.00'));
    final merchantRect = tester.getRect(find.text('كريم'));
    final placeRect = tester.getRect(find.text('الرياض'));
    final bodyWrap = tester.widget<Wrap>(
      find.byKey(const Key('annotated_notification_body')),
    );

    expect(amount.textDirection, TextDirection.ltr);
    expect(currency.textDirection, TextDirection.rtl);
    expect(merchant.textDirection, TextDirection.rtl);
    expect(bodyWrap.textDirection, TextDirection.rtl);
    expect(placeRect.center.dx, lessThan(merchantRect.center.dx));
    expect(merchantRect.center.dx, lessThan(amountRect.center.dx));
  });

  testWidgets('keeps a tapped word highlighted while assigning its role', (
    tester,
  ) async {
    const body = 'Paid 42.50 SAR';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationAnnotator(
            title: 'Sample notification',
            body: body,
            spans: const [],
            onSpansChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('42.50'));
    await tester.pumpAndSettle();

    final token = tester.widget<Container>(
      find.byKey(const ValueKey('annotated_token_5_10')),
    );
    expect(token.decoration, isA<BoxDecoration>());
    expect((token.decoration! as BoxDecoration).border, isNotNull);

    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();

    final dismissedToken = tester.widget<Container>(
      find.byKey(const ValueKey('annotated_token_5_10')),
    );
    expect(dismissedToken.decoration, isA<BoxDecoration>());
    expect((dismissedToken.decoration! as BoxDecoration).border, isNull);
  });

  testWidgets('keeps a selected multiword range highlighted', (tester) async {
    const body = 'Paid at Riyadh Airport';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationAnnotator(
            title: 'Sample notification',
            body: body,
            spans: const [],
            onSpansChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.longPress(find.text('Riyadh'));
    await tester.tap(find.text('Airport'));
    await tester.pumpAndSettle();

    for (final word in ['Riyadh', 'Airport']) {
      final key = word == 'Riyadh'
          ? const ValueKey('annotated_token_8_14')
          : const ValueKey('annotated_token_15_22');
      final token = tester.widget<Container>(find.byKey(key));
      expect(token.decoration, isA<BoxDecoration>());
      expect((token.decoration! as BoxDecoration).border, isNotNull);
    }

    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();

    for (final word in ['Riyadh', 'Airport']) {
      final key = word == 'Riyadh'
          ? const ValueKey('annotated_token_8_14')
          : const ValueKey('annotated_token_15_22');
      final token = tester.widget<Container>(find.byKey(key));
      expect(token.decoration, isA<BoxDecoration>());
      expect((token.decoration! as BoxDecoration).border, isNull);
    }
  });

  testWidgets('splits a mixed-script merchant so the Latin name is tappable', (
    tester,
  ) async {
    const body = 'Paid at بـStarbucks';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationAnnotator(
            title: 'Sample notification',
            body: body,
            spans: const [],
            onSpansChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('بـ'), findsOneWidget);
    expect(find.text('Starbucks'), findsOneWidget);
  });

  testWidgets('nudges the selected range by one character on each side', (
    tester,
  ) async {
    const body = 'Paid 42.50 SAR';
    var assigned = <FieldSpan>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationAnnotator(
            title: 'Sample notification',
            body: body,
            spans: const [],
            onSpansChanged: (spans) => assigned = spans,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Paid'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('scanner_selected_token_preview')),
      findsOneWidget,
    );
    expect(find.text('Paid'), findsWidgets);

    await tester.tap(find.byKey(const Key('scanner_tune_end_in')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('scanner_selected_token_preview')))
          .data,
      'Pai',
    );

    await tester.tap(find.text('scanner_role_merchant').last);
    await tester.pumpAndSettle();

    expect(assigned, hasLength(1));
    expect(assigned.single.role, FieldRole.merchant);
    expect(body.substring(assigned.single.start, assigned.single.end), 'Pai');
  });
}
