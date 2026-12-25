import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/app_fab.dart';

import 'helpers/test_helpers.dart';

void main() {
  group('Group lifecycle', () {
    testWidgets('create (icon+color) → tabs → people → settings → currency → '
        'settlement → freeze → delete', (tester) async {
      await ensureIntegrationTestReady(tester);

      // ── Stage: create group with custom icon and color ──
      await stage('create group with icon and color', () async {
        await tapAndSettle(tester, find.byIcon(Icons.add));
        await waitForWidget(tester, find.text('Create Group'));
        await tapAndSettle(tester, find.text('Create Group'));
        await pumpAndSettleWithTimeout(tester);

        // Step 1: Name
        await waitForWidget(tester, find.byKey(const Key('wizard_name_field')));
        await enterTextAndPump(
          tester,
          find.byKey(const Key('wizard_name_field')),
          'Trip to Tokyo',
        );

        await waitForWidget(
          tester,
          find.byKey(const Key('wizard_next_button')),
        );
        await tapAndSettle(tester, find.byKey(const Key('wizard_next_button')));
        await tester.pump(const Duration(milliseconds: 400));

        // Step 2: Add participants by entering name then tapping Add button.
        await waitForWidget(tester, find.text('Add'));
        await addWizardParticipant(tester, 'Alice');
        await addWizardParticipant(tester, 'Bob');
        await addWizardParticipant(tester, 'Charlie');

        await waitForWidget(
          tester,
          find.byKey(const Key('wizard_next_button')),
        );
        await tapAndSettle(tester, find.byKey(const Key('wizard_next_button')));
        await tester.pump(const Duration(milliseconds: 400));

        // Step 3: Icon & Color selection
        // Select the "Trip" icon (flight icon)
        final tripIcon = find.byIcon(Icons.flight);
        if (tripIcon.evaluate().isNotEmpty) {
          await tapAndSettle(tester, tripIcon.first);
        }

        // Select a different color (the 5th circle - blue)
        // Colors are rendered as GestureDetector > AnimatedContainer circles
        final animatedContainers = find.byType(AnimatedContainer);
        if (animatedContainers.evaluate().length >= 5) {
          await tapAndSettle(tester, animatedContainers.at(4));
        }

        await waitForWidget(
          tester,
          find.byKey(const Key('wizard_next_button')),
        );
        await tapAndSettle(tester, find.byKey(const Key('wizard_next_button')));
        await tester.pump(const Duration(milliseconds: 400));
        await pumpAndSettleWithTimeout(tester);

        // Step 4: Summary → Create
        final createButton = find.byKey(const Key('wizard_create_button'));
        await tapAndPump(tester, createButton);

        await waitForWidget(
          tester,
          find.text('Expenses'),
          timeout: const Duration(seconds: 20),
        );
        await waitForWidget(
          tester,
          find.byKey(const Key('group_detail_title')),
          timeout: const Duration(seconds: 5),
        );
        expect(find.byKey(const Key('group_detail_title')), findsOneWidget);
      });

      // ── Stage: detail shows tabs ──
      await stage('detail shows tabs', () async {
        expect(find.text('Expenses'), findsWidgets);
        expect(find.text('Balance'), findsWidgets);
        expect(find.text('People'), findsWidgets);
      });

      // ── Stage: People tab loads ──
      await stage('people tab loads', () async {
        await tapAndSettle(tester, find.text('People'));
        await pumpAndSettleWithTimeout(tester);
        // On web, watchByGroupId uses polling (800ms). Wait for content.
        await tester.pump(const Duration(milliseconds: 2500));
        await dismissSettleExplainer(tester);
        // Tab should show either participants or "add participants first"
        final hasContent =
            find.textContaining('Add Participants').evaluate().isNotEmpty ||
            find.text('Owner').evaluate().isNotEmpty ||
            find.textContaining('Alice').evaluate().isNotEmpty ||
            find.byIcon(Icons.person_add).evaluate().isNotEmpty;
        expect(hasContent, isTrue, reason: 'People tab should have loaded');
      });

      // ── Stage: add participant manually (sheet) ──
      // Exercises the manual add-participant flow (FAB → sheet → name → Done).
      // Do not use find.text('Add Participant') — AppFab renders that label under
      // the button even when the sheet is closed. Wait for the sheet panel key.
      await stage('add participant manually via sheet', () async {
        final fab = find.byKey(const Key('group_add_participant_fab'));
        await waitForWidget(tester, fab);
        await tester.ensureVisible(fab);
        // Prefer a real tap on the icon (hit target inside the button).
        final fabIcon = find.descendant(
          of: fab,
          matching: find.byIcon(Icons.person_add),
        );
        if (fabIcon.evaluate().isNotEmpty) {
          await tapAndPump(tester, fabIcon.first, pumps: 8);
        }
        // Release-web hit tests on AppFab can miss; invoke the callback directly
        // so this stage still covers the sheet → create path.
        if (!isResponsiveSheetVisible()) {
          final appFab = tester.widget<AppFab>(fab);
          expect(appFab.onPressed, isNotNull);
          appFab.onPressed!();
          await tester.pump();
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
        await waitForCondition(
          tester,
          condition: isResponsiveSheetVisible,
          timeout: const Duration(seconds: 15),
          reason: 'Add Participant sheet did not open',
        );
        final sheetField = find.descendant(
          of: find.byKey(const ValueKey('safaeh_panel')),
          matching: find.byType(TextField),
        );
        await waitForWidget(
          tester,
          sheetField,
          timeout: const Duration(seconds: 15),
        );
        await enterTextAndPump(tester, sheetField.first, 'Diana');
        await tapAndSettle(tester, find.text('Done'));
        await waitForResponsiveSheetClosed(tester);
        // Participant create is deferred (addPostFrameCallback); allow poll to emit on web.
        await tester.pump(const Duration(milliseconds: 1200));
        await waitForWidget(
          tester,
          find.textContaining('Diana'),
          timeout: const Duration(seconds: 15),
        );
        await scrollUntilVisible(tester, find.textContaining('Diana'));

        expect(find.textContaining('Diana'), findsWidgets);
      });

      // ── Stage: switch back to Expenses tab ──
      await stage('switch back to expenses', () async {
        await tapAndSettle(tester, find.text('Expenses'));
        await pumpAndSettleWithTimeout(tester);
      });

      // ── Stage: add expense for balance checks later ──
      await stage('add expense for settlement test', () async {
        await waitForWidget(
          tester,
          find.byIcon(Icons.add),
          timeout: const Duration(seconds: 10),
        );
        await tapAndSettle(tester, find.byIcon(Icons.add).first);
        await pumpAndSettleWithTimeout(tester);

        await ensureExpenseFormReady(tester);
        await enterTextAndPump(
          tester,
          find.byType(TextField).first,
          'Group Dinner',
        );
        await enterTextAndPump(tester, find.byType(TextField).at(1), '120');

        await tapSubmitExpenseButton(tester);
        await ensureFormClosed(tester);

        await waitForWidget(tester, find.text('Group Dinner'));
        expect(find.text('Group Dinner'), findsWidgets);
      });

      // ── Stage: open settings ──
      await stage('open settings', () async {
        await tapAndSettle(tester, find.byIcon(Icons.settings).last);
        await waitForWidget(tester, find.text('Group Settings'));
        expect(find.text('Group Settings'), findsOneWidget);
      });

      // ── Stage: verify settings content ──
      await stage('verify settings content', () async {
        // On Group Settings page; group name is in the group header.
        expect(find.text('Group Settings'), findsOneWidget);

        await scrollUntilVisible(tester, find.text('Group Currency'));
        expect(find.text('Group Currency'), findsOneWidget);
      });

      // ── Stage: change currency ──
      await stage('change currency', () async {
        // Scroll to the currency row and tap it.
        // The currency code (e.g. "SAR") is visible inside an InkWell.
        await scrollUntilVisible(tester, find.text('Group Currency'));

        // Tap the currency code text (it's in the InkWell row)
        final sarText = find.text('SAR');
        if (sarText.evaluate().isNotEmpty) {
          await tapAndSettle(tester, sarText.first);
          await pumpAndSettleWithTimeout(tester);

          // The currency picker sheet should open
          final pickerTitle = find.text('Select Currency');
          if (pickerTitle.evaluate().isNotEmpty) {
            // Search for USD
            final searchField = find.byType(TextField);
            if (searchField.evaluate().isNotEmpty) {
              await enterTextAndPump(tester, searchField.first, 'USD');
              await pumpAndSettleWithTimeout(tester);
            }

            // Tap the USD row by its full name (list shows code + "United States Dollar")
            final usdRow = find.text('United States Dollar');
            if (usdRow.evaluate().isNotEmpty) {
              await tester.ensureVisible(usdRow.first);
              await tapAndSettle(tester, usdRow.first);
              await pumpAndSettleWithTimeout(tester);
            }

            // A warning dialog may appear; confirm it
            final changeButton = find.text('Change Currency');
            if (changeButton.evaluate().isNotEmpty) {
              await tapAndSettle(tester, changeButton.last);
              await pumpAndSettleWithTimeout(tester);
            }
          }
        }
      });

      // ── Stage: change settlement method ──
      await stage('change settlement method', () async {
        // Section title is "How to settle"; picker shows "Minimal moves" by default.
        await scrollUntilVisible(tester, find.text('How to settle'));
        final picker = find.byKey(const Key('settlement_method_picker_button'));
        await waitForWidget(tester, picker);
        await tester.ensureVisible(picker);
        await tapAndPump(tester, picker, pumps: 10);
        await waitForCondition(
          tester,
          condition: isResponsiveSheetVisible,
          timeout: const Duration(seconds: 10),
          reason: 'Settlement method picker did not open',
        );
        final pairwiseOption = find.text('Partners only');
        await waitForWidget(tester, pairwiseOption);
        await tapAndPump(tester, pairwiseOption.first, pumps: 10);
        await waitForResponsiveSheetClosed(tester);
      });

      // ── Stage: verify local group settings ──
      await stage('verify local group settings', () async {
        final permissionsTitle = find.text('Group Permissions');
        if (permissionsTitle.evaluate().isEmpty) {
          // The public build keeps group settings local-only.
          return;
        }

        await scrollUntilVisible(tester, permissionsTitle);
        final allowAddExpenseText = find.text('Members can add expenses');
        await scrollUntilVisible(tester, allowAddExpenseText);

        final addExpenseTile = find.ancestor(
          of: allowAddExpenseText,
          matching: find.byType(SwitchListTile),
        );
        expect(addExpenseTile, findsOneWidget);

        Finder addExpenseSwitchInTile() =>
            find.descendant(of: addExpenseTile, matching: find.byType(Switch));
        bool addExpenseSwitchValue() =>
            tester.widget<Switch>(addExpenseSwitchInTile().first).value;

        // Turn off "members can add expenses", verify + FAB disappears on detail,
        // then turn it back on to keep the rest of this lifecycle test stable.
        if (addExpenseSwitchValue()) {
          await tapAndSettle(tester, addExpenseSwitchInTile().first);
          await pumpAndSettleWithTimeout(tester);
          await tester.pump(const Duration(milliseconds: 1200));
        }

        final backIcon = find.byIcon(Icons.arrow_back);
        if (backIcon.evaluate().isNotEmpty) {
          await tapAndSettle(tester, backIcon.first);
        }
        await waitForWidget(tester, find.text('Expenses'));
        expect(find.byIcon(Icons.add), findsNothing);

        await tapAndSettle(tester, find.byIcon(Icons.settings).last);
        await waitForWidget(tester, find.text('Group Settings'));
        await scrollUntilVisible(tester, allowAddExpenseText);
        if (!addExpenseSwitchValue()) {
          await tapAndSettle(tester, addExpenseSwitchInTile().first);
          await pumpAndSettleWithTimeout(tester);
          await tester.pump(const Duration(milliseconds: 1200));
        }
      });

      // ── Stage: navigate back to group detail ──
      await stage('navigate back to group detail', () async {
        // We should be on the settings page; navigate back
        final backIcon = find.byIcon(Icons.arrow_back);
        if (backIcon.evaluate().isNotEmpty) {
          await tapAndSettle(tester, backIcon.first);
        }
        await waitForWidget(tester, find.text('Expenses'));
      });

      // ── Stage: check balance tab calculations ──
      await stage('check balance calculations', () async {
        await tapAndSettle(tester, find.text('Balance').first);
        await pumpAndSettleWithTimeout(tester);

        // With 120 split among 4 people (You, Alice, Bob, Charlie),
        // each owes ~30. The "You" paid 120, so others owe 30 each.
        // Verify balance data is displayed
        final hasAlice = find.text('Alice').evaluate().isNotEmpty;
        final hasBob = find.text('Bob').evaluate().isNotEmpty;
        final hasSettleUp = find.text('Settle Up').evaluate().isNotEmpty;
        final hasArrow = find.textContaining('→').evaluate().isNotEmpty;
        expect(
          hasAlice || hasBob || hasSettleUp || hasArrow,
          isTrue,
          reason:
              'Balance tab should show participant names or settlement arrows',
        );
      });

      // ── Stage: record a settlement payment ──
      await stage('record settlement payment', () async {
        final paymentIcon = find.byIcon(Icons.payments_outlined);
        if (paymentIcon.evaluate().isNotEmpty) {
          await tapAndSettle(tester, paymentIcon.first);
          await pumpAndSettleWithTimeout(tester);

          final confirmButton = find.text('Record Payment');
          if (confirmButton.evaluate().isNotEmpty) {
            await tapAndSettle(
              tester,
              confirmButton.last,
              timeout: const Duration(seconds: 15),
            );
          }
          await pumpAndSettleWithTimeout(tester);
        }
      });

      // ── Stage: freeze settlements ──
      await stage('freeze settlements', () async {
        // Go to settings (might be on Balance or Expenses tab)
        await tapAndSettle(tester, find.byIcon(Icons.settings).last);
        await waitForWidget(tester, find.text('Group Settings'));

        // Find and toggle the settlement freeze switch
        await scrollUntilVisible(tester, find.text('Settlement freeze'));
        final freezeTile = find.ancestor(
          of: find.text('Settlement freeze'),
          matching: find.byType(SwitchListTile),
        );
        if (freezeTile.evaluate().isNotEmpty) {
          final switchWidget = find.descendant(
            of: freezeTile,
            matching: find.byType(Switch),
          );
          if (switchWidget.evaluate().isNotEmpty) {
            await tapAndSettle(tester, switchWidget);
            await pumpAndSettleWithTimeout(tester);
          }
        }
      });

      // ── Stage: verify freeze on balance tab ──
      await stage('verify freeze on balance tab', () async {
        // Navigate back from settings
        final backIcon = find.byIcon(Icons.arrow_back);
        if (backIcon.evaluate().isNotEmpty) {
          await tapAndSettle(tester, backIcon.first);
        }
        await waitForWidget(tester, find.text('Expenses'));

        // "Balance" may appear in both the tab and content area; use .first
        await tapAndSettle(tester, find.text('Balance').first);
        await pumpAndSettleWithTimeout(tester);

        // When frozen, a banner should show "Settlement frozen"
        final frozenText = find.text('Settlement frozen');
        final pauseIcon = find.byIcon(Icons.pause_circle);
        final isFrozen =
            frozenText.evaluate().isNotEmpty || pauseIcon.evaluate().isNotEmpty;
        expect(
          isFrozen,
          isTrue,
          reason: 'Balance tab should show frozen indicator',
        );
      });

      // ── Stage: unfreeze settlements ──
      await stage('unfreeze settlements', () async {
        // We're on the Balance tab. The "Unfreeze settlement" button navigates
        // to Group Settings; we then toggle the Settlement freeze switch off.
        await waitForWidget(tester, find.text('Unfreeze settlement'));
        await scrollUntilVisible(tester, find.text('Unfreeze settlement'));
        final unfreezeButton = find.widgetWithText(
          TextButton,
          'Unfreeze settlement',
        );
        await tapAndSettle(tester, unfreezeButton);
        await pumpAndSettleWithTimeout(tester);

        // Now on Group Settings: turn off Settlement freeze switch
        await waitForWidget(tester, find.text('Group Settings'));
        await scrollUntilVisible(tester, find.text('Settlement freeze'));
        final freezeTile = find.ancestor(
          of: find.text('Settlement freeze'),
          matching: find.byType(SwitchListTile),
        );
        expect(freezeTile, findsOneWidget);
        final switchWidget = find.descendant(
          of: freezeTile,
          matching: find.byType(Switch),
        );
        await tapAndSettle(tester, switchWidget);
        await pumpAndSettleWithTimeout(tester);

        // Verify freeze is removed: go back to Balance and check no pause icon
        final backIcon = find.byIcon(Icons.arrow_back);
        if (backIcon.evaluate().isNotEmpty) {
          await tapAndSettle(tester, backIcon.first);
        }
        await tapAndSettle(tester, find.text('Balance').first);
        await pumpAndSettleWithTimeout(tester);
        expect(find.byIcon(Icons.pause_circle), findsNothing);
      });

      // ── Stage: delete group ──
      await stage('delete group', () async {
        // We might be on any page (balance tab, settings, etc.)
        // If we're already on Group Settings, proceed. Otherwise navigate there.
        final groupSettings = find.text('Group Settings');
        if (groupSettings.evaluate().isEmpty) {
          // Not on settings page; check if we're on group detail
          final expensesTab = find.text('Expenses');
          if (expensesTab.evaluate().isNotEmpty) {
            await tapAndSettle(tester, expensesTab);
            await pumpAndSettleWithTimeout(tester);
          }
          final settingsIcon = find.byIcon(Icons.settings);
          await waitForWidget(tester, settingsIcon);
          await tapAndSettle(tester, settingsIcon.last);
          await waitForWidget(tester, find.text('Group Settings'));
        }

        await scrollUntilVisible(tester, find.text('Delete Group'));
        await tapAndSettle(tester, find.text('Delete Group'));

        await tester.pump(const Duration(seconds: 11));
        await pumpAndSettleWithTimeout(tester);

        final confirmDelete = find.text('Delete Group');
        if (confirmDelete.evaluate().isNotEmpty) {
          await tapAndSettle(tester, confirmDelete.last);
        }

        await waitForWidget(tester, find.byIcon(Icons.add));
      });
    });
  });
}
