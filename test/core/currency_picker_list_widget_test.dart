import 'package:currency_picker/currency_picker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/utils/currency_helpers.dart';
import 'package:hisab/core/widgets/currency_picker_list.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  testWidgets('AppCurrencyPickerList shows search and currency list', (
    tester,
  ) async {
    await tester.pumpWidget(
      EasyLocalization(
        path: 'assets/translations',
        supportedLocales: const [Locale('en')],
        fallbackLocale: const Locale('en'),
        startLocale: const Locale('en'),
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 400,
              child: AppCurrencyPickerList(
                onSelect: (_) {},
                showSearchField: true,
                showFlag: true,
                showCurrencyCode: true,
                showCurrencyName: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppCurrencyPickerList), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
    // Currency list is built in initState; list view is present
    expect(find.byType(ListView), findsOneWidget);
  });

  testWidgets('currency rows do not inherit the screen top inset', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(padding: const EdgeInsets.only(top: 80)),
          child: child!,
        ),
        home: Scaffold(
          body: SizedBox(
            height: 500,
            child: AppCurrencyPickerList(
              onSelect: (_) {},
              favorite: const ['SAR'],
              showSearchField: true,
              showFlag: true,
              showCurrencyCode: true,
              showCurrencyName: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final searchBottom = tester.getRect(find.byType(TextField)).bottom;
    final firstRowTop = tester.getRect(find.text('SAR').first).top;
    expect(firstRowTop - searchBottom, lessThan(40));
  });

  testWidgets('currency row keeps picker visuals with custom actions', (
    tester,
  ) async {
    var removed = 0;
    final currency = CurrencyHelpers.fromCode('SAR')!;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppCurrencyListRow(
            currency: currency,
            trailing: IconButton(
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => removed++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('SAR'), findsOneWidget);
    expect(find.text(currency.name), findsOneWidget);
    expect(find.text(currency.symbol), findsOneWidget);
    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    expect(removed, 1);
  });

  testWidgets('KZT and PEN symbols stay padded inside a narrow row', (
    tester,
  ) async {
    for (final code in ['KZT', 'PEN']) {
      final currency = CurrencyHelpers.fromCode(code)!;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                child: AppCurrencyListRow(currency: currency),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final rowRect = tester.getRect(find.byType(AppCurrencyListRow));
      final symbolRect = tester.getRect(find.text(currency.symbol));
      expect(symbolRect.left - rowRect.left, greaterThanOrEqualTo(16));
      expect(rowRect.right - symbolRect.right, greaterThanOrEqualTo(16));
    }
  });

  testWidgets('every currency symbol fits a narrow picker row', (tester) async {
    final currencies = CurrencyService()
        .getAll()
        .where(
          (c) => !AppCurrencyPickerList.excludedCurrencyCodes.contains(c.code),
        )
        .toList();

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            children: [
              for (final currency in currencies)
                SizedBox(
                  width: 280,
                  child: AppCurrencyListRow(
                    currency: currency,
                    trailing: const Icon(Icons.remove_circle_outline),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(currencies, isNotEmpty);
  });
}
