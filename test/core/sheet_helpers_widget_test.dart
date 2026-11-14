import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hisab/core/layout/layout_breakpoints.dart';
import 'package:hisab/core/layout/responsive_sheet.dart';
import 'package:hisab/core/navigation/shell_nav_layout.dart';
import 'package:hisab/core/widgets/sheet_helpers.dart';
import 'package:hisab/core/widgets/sheet_option_tile.dart';
import 'package:safaeh/safaeh.dart';

import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  void setTabletViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget buildApp({
    required Future<void> Function(BuildContext context) onOpen,
    Locale locale = const Locale('en'),
  }) {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                onPressed: () => onOpen(ctx),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ],
    );
    return EasyLocalization(
      path: 'assets/translations',
      supportedLocales: testSupportedLocales,
      fallbackLocale: const Locale('en'),
      startLocale: locale,
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets('showConfirmSheet phone shows title, content, and confirm', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showConfirmSheet(
          ctx,
          title: 'Delete item',
          content: 'This cannot be undone.',
          confirmLabel: 'Delete',
          isDestructive: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Delete item'), findsOneWidget);
    expect(find.text('This cannot be undone.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('safaeh_confirm')),
        matching: find.textContaining('Delete'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('safaeh_confirm')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('timed confirm enables only after its delay', (tester) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showTimedConfirmSheet(
          ctx,
          title: 'Delete item',
          content: 'Wait before deleting.',
          confirmLabel: 'Delete',
          isDestructive: true,
          seconds: 2,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Delete item'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('safaeh_confirm')))
          .onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 2));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('safaeh_confirm')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('showConfirmSheet tablet uses Dialog chrome with close', (
    tester,
  ) async {
    setTabletViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showConfirmSheet(
          ctx,
          title: 'Confirm action',
          content: 'Proceed?',
          confirmLabel: 'OK',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('safaeh_panel')), findsOneWidget);
    expect(find.text('Confirm action'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.text('Proceed?'), findsOneWidget);
  });

  testWidgets('sheet morphs from centered dialog to bottom on shrink', (
    tester,
  ) async {
    setTabletViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showConfirmSheet(
          ctx,
          title: 'Resize me',
          content: 'Morph content',
          confirmLabel: 'OK',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close), findsOneWidget);

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('Morph content'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('showOptionPickerSheet uses SheetOptionTile rows', (
    tester,
  ) async {
    setPhoneViewport(tester);
    String? chosen;
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) async {
          chosen = await showOptionPickerSheet<String>(
            ctx,
            title: 'Pick one',
            selected: 'a',
            options: const [
              SheetPickerOption(value: 'a', label: 'Option A'),
              SheetPickerOption(value: 'b', label: 'Option B'),
            ],
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byType(SheetOptionTile), findsNWidgets(2));
    expect(find.text('Option A'), findsOneWidget);
    await tester.tap(find.text('Option B'));
    await tester.pumpAndSettle();
    expect(chosen, 'b');
  });

  testWidgets('showOptionPickerSheet uses the Safaeh outer phone title', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showOptionPickerSheet<String>(
          ctx,
          title: 'Pick one',
          options: const [SheetPickerOption(value: 'a', label: 'Option A')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final panelTop = tester
        .getRect(find.byKey(const ValueKey('safaeh_panel')))
        .top;
    final titleTop = tester.getRect(find.text('Pick one')).top;
    expect(titleTop - panelTop, lessThan(32));
  });

  testWidgets('custom title actions stay on the Safaeh title row', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showResponsiveSheet<void>(
          context: ctx,
          title: 'Favorite Currencies',
          titleBuilder: (context, style) => Row(
            children: [
              Expanded(child: Text('Favorite Currencies', style: style)),
              IconButton(
                key: const ValueKey('title_row_action'),
                onPressed: () {},
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          child: const SizedBox(height: 120),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final title = tester.getRect(find.text('Favorite Currencies'));
    final action = tester.getRect(
      find.byKey(const ValueKey('title_row_action')),
    );
    expect((title.center.dy - action.center.dy).abs(), lessThan(12));
  });

  testWidgets('wide sheet stays viewport-centered when reservedWidth is set', (
    tester,
  ) async {
    setTabletViewport(tester);
    addTearDown(() => ShellNavLayout.reservedWidth.value = 0);
    ShellNavLayout.reservedWidth.value = LayoutBreakpoints.shellNavWidth;

    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showResponsiveSheet<void>(
          context: ctx,
          title: 'Centered modal',
          centerInFullViewport: false,
          child: const SizedBox(
            key: ValueKey('centered_modal_body'),
            height: 80,
            width: 200,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final modal = tester.getRect(find.byKey(const ValueKey('safaeh_panel')));
    final viewportCenterX = tester.view.physicalSize.width / 2;
    expect(modal.center.dx, closeTo(viewportCenterX, 1));
  });

  testWidgets('showOptionPickerSheet supports subtitle, disabled, and header', (
    tester,
  ) async {
    setPhoneViewport(tester);
    String? chosen;
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) async {
          chosen = await showOptionPickerSheet<String>(
            ctx,
            title: 'Import',
            header: const Text('Preview counts'),
            options: const [
              SheetPickerOption(
                value: 'add',
                label: 'Add copies',
                subtitle: 'Keeps existing data',
              ),
              SheetPickerOption(
                value: 'replace',
                label: 'Replace',
                subtitle: 'Requires offline mode',
                enabled: false,
              ),
            ],
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Preview counts'), findsOneWidget);
    expect(find.text('Keeps existing data'), findsOneWidget);
    expect(find.text('Requires offline mode'), findsOneWidget);

    final disabled = tester.widget<SheetOptionTile>(
      find.widgetWithText(SheetOptionTile, 'Replace'),
    );
    expect(disabled.enabled, isFalse);

    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(chosen, isNull);
    expect(find.byType(SheetOptionTile), findsNWidgets(2));

    await tester.tap(find.text('Add copies'));
    await tester.pumpAndSettle();
    expect(chosen, 'add');
  });

  testWidgets('option picker can keep the sheet open for persistent changes', (
    tester,
  ) async {
    setPhoneViewport(tester);
    String? changed;
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showOptionPickerSheet<String>(
          ctx,
          title: 'Display',
          selected: 'a',
          onSelected: (value) => changed = value,
          options: const [
            SheetPickerOption(value: 'a', label: 'Option A'),
            SheetPickerOption(value: 'b', label: 'Option B'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Option B'));
    await tester.pump();
    expect(changed, 'b');
    expect(find.byType(SheetOptionTile), findsNWidgets(2));
    expect(
      tester
          .widget<SheetOptionTile>(
            find.widgetWithText(SheetOptionTile, 'Option B'),
          )
          .selected,
      isTrue,
    );
  });

  testWidgets('showActionSheet uses shared rows and returns action value', (
    tester,
  ) async {
    setPhoneViewport(tester);
    String? chosen;
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) async {
          chosen = await showActionSheet<String>(
            ctx,
            title: 'Actions',
            actions: const [
              SheetAction(
                value: 'edit',
                label: 'Edit',
                leading: Icon(Icons.edit_outlined),
              ),
              SheetAction(
                value: 'delete',
                label: 'Delete',
                leading: Icon(Icons.delete_outline),
                destructive: true,
              ),
            ],
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byType(SheetOptionTile), findsNWidgets(2));
    expect(
      tester
          .widget<SheetOptionTile>(
            find.widgetWithText(SheetOptionTile, 'Delete'),
          )
          .destructive,
      isTrue,
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(chosen, 'edit');
  });

  testWidgets('multi option picker stages changes until Done', (tester) async {
    setPhoneViewport(tester);
    List<String>? chosen;
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) async {
          chosen = await showMultiOptionPickerSheet<String>(
            ctx,
            title: 'Share with groups',
            selected: const ['a'],
            options: const [
              SheetPickerOption(value: 'a', label: 'Group A'),
              SheetPickerOption(value: 'b', label: 'Group B'),
            ],
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Group B'));
    await tester.pump();
    expect(chosen, isNull);
    await tester.tap(find.byKey(const ValueKey('safaeh_multi_done')));
    await tester.pumpAndSettle();
    expect(chosen, unorderedEquals(['a', 'b']));
  });

  testWidgets('showInfoSheet uses the shared panel and action footer', (
    tester,
  ) async {
    setPhoneViewport(tester);
    bool? accepted;
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) async {
          accepted = await showInfoSheet(
            ctx,
            title: 'Permission needed',
            content: 'Open system settings to continue.',
            primaryLabel: 'Open settings',
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byType(SafaehContentPanel), findsOneWidget);
    expect(find.text('Open system settings to continue.'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(accepted, isTrue);
  });

  testWidgets('timed confirmation renders structured details in one panel', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showTimedConfirmSheet(
          ctx,
          title: 'Delete data',
          content: 'This cannot be undone.',
          confirmLabel: 'Delete',
          seconds: 1,
          isDestructive: true,
          details: const CheckboxListTile(
            value: true,
            onChanged: null,
            title: Text('Also delete local data'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byType(SafaehContentPanel), findsOneWidget);
    expect(find.text('Also delete local data'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('safaeh_confirm')))
          .onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('safaeh_confirm')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('text input sheet lifts above keyboard viewInsets', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(onOpen: (ctx) => showTextInputSheet(ctx, title: 'Tag name')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final panel = find.byKey(const ValueKey('safaeh_panel'));
    expect(panel, findsOneWidget);
    final beforeBottom = tester.getBottomLeft(panel).dy;

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    final afterBottom = tester.getBottomLeft(panel).dy;
    expect(afterBottom, lessThan(beforeBottom));
    expect(afterBottom, closeTo(beforeBottom - 300, 1));
    // Field stays in the visible band above the IME.
    expect(tester.getBottomLeft(find.byType(TextField)).dy, lessThan(500));
  });

  testWidgets('tablet text sheet stays above keyboard viewInsets', (
    tester,
  ) async {
    setTabletViewport(tester);
    await tester.pumpWidget(
      buildApp(onOpen: (ctx) => showTextInputSheet(ctx, title: 'Tag name')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final panel = find.byKey(const ValueKey('safaeh_panel'));
    final beforeBottom = tester.getBottomLeft(panel).dy;

    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    final afterBottom = tester.getBottomLeft(panel).dy;
    expect(afterBottom, lessThan(beforeBottom));
    expect(afterBottom, lessThanOrEqualTo(800 - 280 + 0.5));
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('confirm sheet without fields still lays out with viewInsets', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showConfirmSheet(
          ctx,
          title: 'Confirm',
          content: 'No fields here',
          confirmLabel: 'OK',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(find.text('No fields here'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('safaeh_panel'))).dy,
      closeTo(500, 1),
    );
  });

  testWidgets('keyboard dismiss does not replay modal height animation', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(onOpen: (ctx) => showTextInputSheet(ctx, title: 'Tag name')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final panel = find.byKey(const ValueKey('safaeh_panel'));
    final restingBottom = tester.getBottomLeft(panel).dy;

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump(); // one frame — IME pad must apply immediately
    expect(tester.getBottomLeft(panel).dy, closeTo(restingBottom - 300, 1));

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester
        .pump(); // one frame — must already be back, not mid 320ms morph
    expect(tester.getBottomLeft(panel).dy, closeTo(restingBottom, 1));
  });

  testWidgets('home-indicator inset does not jump when keyboard opens', (
    tester,
  ) async {
    setPhoneViewport(tester);
    // Simulate gesture-nav inset collapsing into viewInsets on IME show.
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);

    await tester.pumpWidget(
      buildApp(onOpen: (ctx) => showTextInputSheet(ctx, title: 'Tag name')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final panel = find.byKey(const ValueKey('safaeh_panel'));
    final beforeBottom = tester.getBottomLeft(panel).dy;
    final beforeHeight = tester.getSize(panel).height;

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    tester.view.padding = FakeViewPadding.zero; // consumed while IME visible
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();

    final afterBottom = tester.getBottomLeft(panel).dy;
    final afterHeight = tester.getSize(panel).height;
    // With IME up, the host applies the inset outside the panel and the
    // phone safe-area padding is disabled. The panel therefore sits flush on
    // the keyboard with no home-indicator gap.
    expect(afterBottom, closeTo(beforeBottom - 300, 1));
    // The home-indicator padding is intentionally removed while the IME is
    // visible, so the panel loses only that 34 px inset rather than retaining
    // a dead gap above the keyboard.
    expect(afterHeight, closeTo(beforeHeight - 34, 1));
  });

  testWidgets('IME inset tracked frame-by-frame without modal lag', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(onOpen: (ctx) => showTextInputSheet(ctx, title: 'Tag name')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final panel = find.byKey(const ValueKey('safaeh_panel'));
    final restingBottom = tester.getBottomLeft(panel).dy;

    addTearDown(tester.view.resetViewInsets);
    for (final inset in [60.0, 150.0, 280.0, 150.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump();
      expect(
        tester.getBottomLeft(panel).dy,
        closeTo(restingBottom - inset, 1),
        reason: 'panel must track IME inset=$inset on the same frame',
      );
    }
  });

  testWidgets('default-maxHeight sheet does not animate height with IME', (
    tester,
  ) async {
    setPhoneViewport(tester);
    // Mirrors sign-in / edit-profile: no caller maxHeight (uses size*0.92).
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showResponsiveSheet<void>(
          context: ctx,
          title: 'Sign in',
          child: buildSheetShell(
            ctx,
            title: 'Sign in',
            body: Column(
              mainAxisSize: MainAxisSize.min,
              children: List<Widget>.generate(
                12,
                (i) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    decoration: InputDecoration(labelText: 'Field $i'),
                  ),
                ),
              ),
            ),
            actions: [
              FilledButton(onPressed: () {}, child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final panel = find.byKey(const ValueKey('safaeh_panel'));
    final restingBottom = tester.getBottomLeft(panel).dy;

    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(tester.getBottomLeft(panel).dy, closeTo(restingBottom - 320, 1));

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(tester.getBottomLeft(panel).dy, closeTo(restingBottom, 1));
    // Still settled after modal duration — no late height morph.
    await tester.pump(const Duration(milliseconds: 320));
    expect(tester.getBottomLeft(panel).dy, closeTo(restingBottom, 1));
  });

  testWidgets('phone sheet drags down to dismiss', (tester) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showConfirmSheet(
          ctx,
          title: 'Confirm',
          content: 'Drag me',
          confirmLabel: 'OK',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('safaeh_panel')), findsOneWidget);

    await tester.drag(
      find.byKey(const ValueKey('safaeh_drag_handle')),
      const Offset(0, 200),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('safaeh_panel')), findsNothing);
  });

  testWidgets('phone sheet snaps back when the drag is short', (tester) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showConfirmSheet(
          ctx,
          title: 'Confirm',
          content: 'Stay open',
          confirmLabel: 'OK',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final handle = find.byKey(const ValueKey('safaeh_drag_handle'));
    final panel = find.byKey(const ValueKey('safaeh_panel'));
    final before = tester.getTopLeft(panel).dy;

    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 4));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(tester.getTopLeft(panel).dy, greaterThan(before + 8));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(panel).dy, closeTo(before, 1));
    expect(panel, findsOneWidget);
  });

  testWidgets('tablet dialog is not drag-dismissed', (tester) async {
    setTabletViewport(tester);
    await tester.pumpWidget(
      buildApp(
        onOpen: (ctx) => showConfirmSheet(
          ctx,
          title: 'Confirm',
          content: 'Centered',
          confirmLabel: 'OK',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('safaeh_drag_handle')), findsNothing);
    final panel = find.byKey(const ValueKey('safaeh_panel'));
    await tester.drag(panel, const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(panel, findsOneWidget);
  });
}
