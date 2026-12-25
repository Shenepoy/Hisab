import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'test_bootstrap.dart';

/// Records stage progress in the binding's reportData so the web driver
/// can display which stage passed/failed even when failure details are empty.
/// Also prints to the console so you can see where a test failed when running
/// integration tests.
void recordStage(String testName, String info) {
  debugPrint('[integration stage] [$testName] $info');
  try {
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    binding.reportData ??= <String, dynamic>{};
    final log = (binding.reportData!['stage_log'] as List<dynamic>?) ?? [];
    log.add('[$testName] $info');
    binding.reportData!['stage_log'] = log;
    binding.reportData!['last_stage'] = '[$testName] $info';
  } catch (_) {}
}

/// [pumpAndSettle] with a configurable timeout (default 30s).
Future<void> pumpAndSettleWithTimeout(
  WidgetTester tester, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    timeout,
  );
}

/// Tap a widget and wait for animations to settle.
Future<void> tapAndSettle(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  await tester.tap(finder);
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    timeout,
  );
}

/// Finds a tappable control by visible label with a resilient fallback order.
Finder actionByLabel(WidgetTester tester, String label) {
  final candidates = <Finder>[
    find.widgetWithText(FilledButton, label),
    find.widgetWithText(OutlinedButton, label),
    find.widgetWithText(TextButton, label),
    find.text(label),
  ];
  for (final candidate in candidates) {
    if (candidate.evaluate().isNotEmpty) return candidate.first;
  }
  return find.text(label);
}

/// Returns the first text finder that exists from [labels], or falls back to
/// the first label so expectations fail with a meaningful finder.
Finder textAnyOf(WidgetTester tester, List<String> labels) {
  for (final label in labels) {
    final f = find.text(label);
    if (f.evaluate().isNotEmpty) return f.first;
  }
  return find.text(labels.first);
}

/// Wait for any text in [labels] to appear and return its finder.
Future<Finder> waitForAnyText(
  WidgetTester tester,
  List<String> labels, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    for (final label in labels) {
      final f = find.text(label);
      if (f.evaluate().isNotEmpty) return f.first;
    }
  }
  throw TestFailure('Timed out waiting for any of: ${labels.join(", ")}');
}

/// Tap the first visible text match from [labels], then settle.
Future<void> tapAnyText(
  WidgetTester tester,
  List<String> labels, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final target = await waitForAnyText(tester, labels, timeout: timeout);
  await tapAndSettle(tester, target, timeout: timeout);
}

/// Like [tapAnyText] but uses explicit pumps instead of [pumpAndSettle].
/// Prefer this when background animations prevent the UI from settling.
Future<void> tapAnyPump(
  WidgetTester tester,
  List<String> labels, {
  Duration timeout = const Duration(seconds: 15),
  int pumps = 20,
}) async {
  final target = await waitForAnyText(tester, labels, timeout: timeout);
  await tapAndPump(tester, target, pumps: pumps);
}

/// Tap a widget and pump manually (no pumpAndSettle). Use this for buttons
/// that trigger async operations like DB writes + navigation, where
/// pumpAndSettle would return before the Future completes.
Future<void> tapAndPump(
  WidgetTester tester,
  Finder finder, {
  int pumps = 20,
  Duration interval = const Duration(milliseconds: 200),
}) async {
  await tester.tap(finder);
  for (var i = 0; i < pumps; i++) {
    await tester.pump(interval);
  }
}

/// Add a participant in the group create wizard (Step 2: people). Scrolls the
/// Add button into view before tapping (fixes Android hit-test when button is
/// off-screen or obscured), uses a longer settle timeout, and on Android an
/// extra pump after each Add so the list and next text field are ready.
Future<void> addWizardParticipant(WidgetTester tester, String name) async {
  await enterTextAndPump(tester, find.byType(TextField).last, name);
  // Use the actual FilledButton so hit-test lands on the tappable widget; find.text('Add')
  // can resolve to a Text whose center hits an offstage or non-hit-testable ancestor.
  final addButton = find.widgetWithText(FilledButton, 'Add');
  if (addButton.evaluate().isNotEmpty) {
    await tester.ensureVisible(addButton.first);
    await tester.pump(const Duration(milliseconds: 300));
    await pumpAndSettleWithTimeout(tester, timeout: const Duration(seconds: 3));
  }
  await tapAndSettle(
    tester,
    find.widgetWithText(FilledButton, 'Add'),
    timeout: const Duration(seconds: 15),
  );
  if (defaultTargetPlatform == TargetPlatform.android) {
    await tester.pump(const Duration(milliseconds: 1200));
  }
}

/// Enter text into a field and pump. Falls back to direct controller
/// manipulation when [tester.enterText] doesn't work (e.g. web release).
Future<void> enterTextAndPump(
  WidgetTester tester,
  Finder finder,
  String text, {
  Duration pumpDuration = const Duration(milliseconds: 300),
}) async {
  await tester.enterText(finder, text);
  await tester.pump(pumpDuration);

  // Verify the text was applied; set via controller as fallback for web.
  try {
    final editableFinder = find.descendant(
      of: finder,
      matching: find.byType(EditableText),
    );
    if (editableFinder.evaluate().isNotEmpty) {
      final editable = tester.widget<EditableText>(editableFinder.first);
      if (editable.controller.text != text) {
        editable.controller.text = text;
        editable.controller.selection = TextSelection.collapsed(
          offset: text.length,
        );
        await tester.pump(pumpDuration);
      }
    }
  } catch (_) {}
}

/// Poll until [finder] finds at least one widget, or throw after [timeout].
Future<void> waitForWidget(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return;
  }
  expect(finder, findsWidgets, reason: 'Timed out waiting for $finder');
}

/// Polls a synchronous [condition] while pumping frames until it becomes true.
Future<void> waitForCondition(
  WidgetTester tester, {
  required bool Function() condition,
  Duration timeout = const Duration(seconds: 15),
  Duration interval = const Duration(milliseconds: 200),
  String reason = 'Timed out waiting for condition',
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    if (condition()) return;
    await tester.pump(interval);
  }
  throw TestFailure(reason);
}

/// Polls an async [load] function until [isReady] returns true for the result.
Future<T> waitForAsyncResult<T>(
  WidgetTester tester, {
  required Future<T> Function() load,
  required bool Function(T value) isReady,
  Duration timeout = const Duration(seconds: 20),
  Duration interval = const Duration(milliseconds: 500),
  String reason = 'Timed out waiting for async result',
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    final value = await load();
    if (isReady(value)) return value;
    await tester.pump(interval);
  }
  throw TestFailure(reason);
}

/// Scroll until [finder] is visible, using [tester.ensureVisible] when the
/// widget is already in the tree, or manual drag-scrolling otherwise.
///
/// Avoids [pumpAndSettle] entirely — background animations (UpgradeAlert,
/// status indicators and loaders prevent settling and can also cause scroll physics
/// to drift lazy-list items back out of view during the settle window.
Future<void> scrollUntilVisible(
  WidgetTester tester,
  Finder finder, {
  Finder? scrollable,
  double delta = -200,
  int maxScrolls = 50,
}) async {
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder.first);
    await tester.pump(const Duration(milliseconds: 300));
    return;
  }
  final scrollCandidates = scrollable ?? find.byType(Scrollable);
  if (scrollCandidates.evaluate().isEmpty) {
    expect(
      finder,
      findsWidgets,
      reason: 'Could not scroll to $finder (no Scrollable found)',
    );
    return;
  }
  final scrollFinder = scrollCandidates.first;
  for (var i = 0; i < maxScrolls; i++) {
    await tester.drag(scrollFinder, Offset(0, delta));
    await tester.pump(const Duration(milliseconds: 300));
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder.first);
      await tester.pump(const Duration(milliseconds: 300));
      return;
    }
  }
  expect(finder, findsWidgets, reason: 'Could not scroll to $finder');
}

/// Tap the expense form's submit button ("Add Expense" / "Submit") reliably.
/// Uses [FilledButton] type to avoid ambiguity with the AppBar title.
Future<void> tapSubmitExpenseButton(WidgetTester tester) async {
  var submitButton = find.widgetWithText(FilledButton, 'Add Expense');
  if (submitButton.evaluate().isEmpty) {
    submitButton = find.widgetWithText(FilledButton, 'Submit');
  }
  if (submitButton.evaluate().isNotEmpty) {
    await tester.ensureVisible(submitButton);
    await tapAndSettle(
      tester,
      submitButton,
      timeout: const Duration(seconds: 15),
    );
  }
  await tester.pump(const Duration(seconds: 1));
}

/// Wait until the expense form has at least title and amount fields (2 TextFields).
/// Call after opening the expense form (tap add FAB) to avoid "No element" when using .at(1).
Future<void> ensureExpenseFormReady(
  WidgetTester tester, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (find.byType(TextField).evaluate().length >= 2) return;
  }
  throw TestFailure(
    'Expense form did not show title and amount fields within ${timeout.inSeconds}s',
  );
}

/// After calling [tapSubmitExpenseButton], call this to ensure we're not
/// stuck on the expense form. On web, the form save sometimes fails silently;
/// this navigates back if the form submit button is still showing.
Future<void> ensureFormClosed(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  // If the submit button is still visible, the form didn't close
  final formStillOpen =
      find.widgetWithText(FilledButton, 'Add Expense').evaluate().isNotEmpty ||
      find.widgetWithText(FilledButton, 'Submit').evaluate().isNotEmpty;
  if (formStillOpen) {
    final back = find.byIcon(Icons.arrow_back);
    if (back.evaluate().isNotEmpty) {
      await tapAndSettle(tester, back.first);
      await pumpAndSettleWithTimeout(tester);
    }
  }
}

/// Advance time so app [Timer]s (chrome collapse, toasts) can finish.
///
/// Integration [testWidgets] fails after the body returns if a [Timer] is still
/// pending — even when every [stage] already PASSED (empty failureDetails on
/// web release). Keep this ≥ longest toast auto-close (8s).
Future<void> drainAppTimers(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 10));
}

/// Install a [FlutterError.onError] logger into [reportData] for the duration
/// of the current test. Call at the start of long suites that fail with empty
/// details on web release.
void installFlutterErrorStageLogger() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    recordStage(
      'FlutterError',
      '${details.exceptionAsString()}\n${details.stack ?? StackTrace.empty}',
    );
    previous?.call(details);
  };
  addTearDown(() {
    FlutterError.onError = previous;
  });
}

/// True when [showResponsiveSheet] / [showConfirmSheet] chrome is on screen.
///
/// Sheets use [showGeneralDialog], not [BottomSheet] / [Dialog], so type
/// finders alone miss them.
bool isResponsiveSheetVisible() {
  return find.byKey(const ValueKey('safaeh_panel')).evaluate().isNotEmpty;
}

/// Opens a group's or list's settings from the menu in its title bar.
Future<void> openGroupSettings(WidgetTester tester) async {
  final menu = find.byKey(const Key('group_detail_menu'));
  await waitForWidget(tester, menu);
  await tapAndSettle(tester, menu);
  await tapAndSettle(
    tester,
    find.widgetWithText(PopupMenuItem<String>, 'Settings'),
  );
}

/// Closes the on-screen keyboard. Text entered by a test bypasses the platform
/// input connection, so a real keyboard can stay open and hide the shell's
/// bottom navigation.
Future<void> hideKeyboard(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  await waitForCondition(
    tester,
    condition: () => tester.view.viewInsets.bottom == 0,
    reason: 'Keyboard did not close',
  );
}

/// Closes the "How settling works" sheet, which opens by itself the first time
/// the balance view is built. Does nothing when it does not appear.
Future<void> dismissSettleExplainer(WidgetTester tester) async {
  final gotIt = find.widgetWithText(FilledButton, 'Got it');
  final end = DateTime.now().add(const Duration(seconds: 3));
  while (gotIt.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) return;
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tapAndSettle(tester, gotIt.first);
  await waitForResponsiveSheetClosed(tester);
}

/// Waits until the adaptive sheet/dialog is gone (or [timeout] elapses).
Future<void> waitForResponsiveSheetClosed(
  WidgetTester tester, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    if (!isResponsiveSheetVisible()) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Wraps a logical test stage so failures include the stage name.
/// On web, also records progress in the binding's reportData for diagnostics.
Future<void> stage(String name, Future<void> Function() body) async {
  recordStage(name, 'STARTED');
  try {
    await body();
    recordStage(name, 'PASSED');
  } catch (e, st) {
    recordStage(name, 'FAILED: $e');
    Error.throwWithStackTrace(TestFailure('FAILED at stage "$name": $e'), st);
  }
}

/// Bootstrap guard: call at the start of each test group.
/// Throws [TestFailure] with a descriptive message if bootstrap returned false.
void ensureBootstrapReady(bool ready, {String? reason}) {
  if (!ready) {
    final suffix = (reason != null && reason.trim().isNotEmpty)
        ? ' Reason: $reason'
        : '';
    throw TestFailure('Integration test bootstrap failed.$suffix');
  }
}

/// Runs the integration test app, ensures bootstrap succeeded, and waits for
/// the home FAB (Icons.add) to be visible. Call at the start of each test that
/// expects the app to be on the home screen.
Future<void> ensureIntegrationTestReady(
  WidgetTester tester, {
  bool skipOnboarding = true,
  Duration? waitTimeout,
}) async {
  recordStage('ensureIntegrationTestReady', 'STARTED');
  final ready = await runIntegrationTestApp(skipOnboarding: skipOnboarding);
  ensureBootstrapReady(ready, reason: lastBootstrapFailureReason);
  await waitForWidget(
    tester,
    find.byIcon(Icons.add),
    timeout: waitTimeout ?? const Duration(seconds: 30),
  );
  recordStage('ensureIntegrationTestReady', 'PASSED');
}
