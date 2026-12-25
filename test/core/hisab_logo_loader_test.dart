import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hisab/core/celebration/celebration_host.dart';
import 'package:hisab/core/startup/mobile_startup_splash.dart';
import 'package:hisab/core/widgets/hisab_logo_loader.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/theme/blood_orange_theme.dart';
import 'package:hisab/core/theme/flex_theme_builder.dart';

void main() {
  testWidgets('the local app can mount its overlay before MaterialApp', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MobileStartupSplash(
          child: CelebrationHost(child: SizedBox.shrink()),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(HisabLogoLoader), findsOneWidget);
  });

  testWidgets('mobile startup renders before services and yields the root', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.localeTestValue = const Locale('ar');
    addTearDown(dispatcher.clearLocaleTestValue);
    await tester.pumpWidget(const MobileStartupSplash());

    final loader = find.byType(HisabLogoLoader);
    expect(
      tester.widget<HisabLogoLoader>(loader).motion,
      HisabLoaderMotion.wedgeRelay,
    );
    expect(tester.getSize(loader), const Size.square(64));
    expect(
      tester.getCenter(loader),
      tester.getCenter(find.byType(MobileStartupSplash)),
    );
    expect(
      tester.widget<ColoredBox>(find.byType(ColoredBox)).color,
      const Color(0xFF000000),
    );
    expect(find.bySemanticsLabel('جارٍ التحميل…'), findsOneWidget);
    expect(find.byType(Navigator), findsNothing);

    final page = GlobalKey();
    final initialized = ValueNotifier(false);
    addTearDown(initialized.dispose);
    var readyCalls = 0;
    await tester.pumpWidget(
      MobileStartupSplash(
        onReady: () => readyCalls++,
        child: ValueListenableBuilder<bool>(
          valueListenable: initialized,
          builder: (context, ready, _) {
            if (ready) MobileStartupSplash.pageBuilt(context);
            return SizedBox.expand(key: page);
          },
        ),
      ),
    );
    final mountedPage = page.currentContext;
    await tester.pump(const Duration(milliseconds: 400));
    expect(loader, findsOneWidget);
    expect(readyCalls, 0);

    initialized.value = true;
    await tester.pumpAndSettle();
    expect(loader, findsNothing);
    expect(readyCalls, 1);
    expect(page.currentContext, same(mountedPage));
    expect(tester.takeException(), isNull);
  });

  group('the launch logo', () {
    late ValueNotifier<Widget> body;
    setUp(() => body = ValueNotifier(const Center(child: HisabLogoLoader())));
    tearDown(() => body.dispose());

    Future<void> open(WidgetTester tester, {bool stillLogo = false}) =>
        tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: stillLogo),
            child: MobileStartupSplash(
              child: Builder(
                builder: (context) {
                  MobileStartupSplash.pageBuilt(context);
                  return Directionality(
                    textDirection: TextDirection.ltr,
                    child: ValueListenableBuilder(
                      valueListenable: body,
                      builder: (_, value, _) => value,
                    ),
                  );
                },
              ),
            ),
          ),
        );
    final logo = find.byWidgetPredicate(
      (widget) => widget is HisabLogoLoader && widget.size == 64,
    );
    Future<void> play(WidgetTester tester, int milliseconds) async {
      for (var t = 0; t < milliseconds; t += 20) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    testWidgets('finishes a loop even when the page is ready at once', (
      tester,
    ) async {
      body.value = const Text('Trip');
      await open(tester);
      await play(tester, 1400);
      expect(logo, findsOneWidget);
      await play(tester, 100);
      expect(logo, findsNothing);
      expect(find.text('Trip'), findsOneWidget);
    });

    testWidgets('does not skip part of a loop when startup is busy', (
      tester,
    ) async {
      body.value = const Text('Trip');
      await open(tester);
      await play(tester, 400);
      await tester.pump(const Duration(seconds: 2));
      await play(tester, 900);
      expect(logo, findsOneWidget);
      await play(tester, 200);
      expect(logo, findsNothing);
    });

    testWidgets('waits for the page instead of showing its smaller loader', (
      tester,
    ) async {
      await open(tester);
      await play(tester, 1800);
      expect(logo, findsOneWidget);
      // The logo is resting after its first loop, so the page opens at once.
      body.value = const Text('Trip');
      await play(tester, 100);
      expect(find.byType(HisabLogoLoader), findsNothing);
    });

    testWidgets('never leaves in the middle of a second loop', (tester) async {
      await open(tester);
      await play(tester, 3000);
      body.value = const Text('Trip');
      await play(tester, 700);
      expect(logo, findsOneWidget);
      await play(tester, 500);
      expect(find.byType(HisabLogoLoader), findsNothing);
    });

    testWidgets('gives up on a page that keeps loading', (tester) async {
      await open(tester);
      await play(tester, 3900);
      expect(logo, findsOneWidget);
      await play(tester, 200);
      expect(logo, findsNothing);
      expect(find.byType(HisabLogoLoader), findsOneWidget);
    });

    testWidgets('ignores loaders on hidden tabs', (tester) async {
      body.value = const Stack(
        textDirection: TextDirection.ltr,
        children: [
          Text('Trip'),
          Offstage(child: HisabLogoLoader()),
          TickerMode(enabled: false, child: HisabLogoLoader()),
        ],
      );
      await open(tester);
      await play(tester, 1500);
      expect(logo, findsNothing);
    });

    testWidgets('does not hold the page when motion is reduced', (
      tester,
    ) async {
      await open(tester, stillLogo: true);
      await play(tester, 300);
      expect(logo, findsOneWidget);
      body.value = const Text('Trip');
      await play(tester, 100);
      expect(logo, findsNothing);
    });
  });

  testWidgets('the status bar follows the page after the launch logo', (
    tester,
  ) async {
    final mode = ValueNotifier(ThemeMode.light);
    addTearDown(mode.dispose);
    Brightness? icons() => SystemChrome.latestStyle?.statusBarIconBrightness;
    await tester.pumpWidget(
      MobileStartupSplash(
        child: ValueListenableBuilder(
          valueListenable: mode,
          builder: (_, value, _) => MaterialApp(
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            themeMode: value,
            themeAnimationDuration: Duration.zero,
            builder: (context, child) {
              MobileStartupSplash.pageBuilt(context);
              return child!;
            },
            // No app bar, so nothing on the page sets the status bar.
            home: const Text('Trip'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(icons(), Brightness.light);
    await tester.pumpAndSettle();
    expect(find.byType(HisabLogoLoader), findsNothing);
    expect(icons(), Brightness.dark);
    expect(SystemChrome.latestStyle?.systemNavigationBarColor, isNull);
    mode.value = ThemeMode.dark;
    await tester.pumpAndSettle();
    expect(icons(), Brightness.light);
  });

  testWidgets(
    'both motions paint on the AMOLED canvas and respect reduced motion',
    (tester) async {
      final capture = GlobalKey();
      final theme = FlexThemeBuilder.dark(
        themeScheme: BloodOrangeTheme.id,
        themeColorValue: 0,
        amoled: true,
      );
      Future<void> show(
        HisabLoaderMotion motion, {
        bool reduced = false,
        bool enabled = true,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Center(
              child: SizedBox.square(
                dimension: 100,
                child: RepaintBoundary(
                  key: capture,
                  child: Scaffold(
                    body: Center(
                      child: MediaQuery(
                        data: MediaQueryData(disableAnimations: reduced),
                        child: TickerMode(
                          enabled: enabled,
                          child: HisabLogoLoader(
                            size: 72,
                            motion: motion,
                            semanticsLabel: 'Activity',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      Future<Uint8List> pixels() async {
        final boundary =
            capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final data = await tester.runAsync(() async {
          final frame = await boundary.toImage();
          try {
            final bytes = (await frame.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
            // Sample both the scaffold and the transparent corners inside the 72px logo.
            for (final (x, y) in [
              (0, 0),
              (99, 99),
              (15, 15),
              (84, 15),
              (15, 84),
              (84, 84),
            ]) {
              final offset = (100 * y + x) * 4;
              expect(bytes.sublist(offset, offset + 4), [0, 0, 0, 255]);
            }
            return bytes;
          } finally {
            frame.dispose();
          }
        });
        return data!;
      }

      bool hasInk(Uint8List bytes, int red, int green, int blue) {
        for (var i = 0; i < bytes.length; i += 4) {
          if (bytes[i] == red &&
              bytes[i + 1] == green &&
              bytes[i + 2] == blue &&
              bytes[i + 3] == 255) {
            return true;
          }
        }
        return false;
      }

      Uint8List? still;
      for (final motion in HisabLoaderMotion.values) {
        await show(motion);
        expect(find.bySemanticsLabel('Activity'), findsOneWidget);
        final initial = await pixels();
        await tester.pump(motion.duration * 0.4);
        final animated = await pixels();
        expect(listEquals(animated, initial), isFalse);
        expect(
          hasInk(animated, 0xf8, 0xf1, 0xdf),
          motion == HisabLoaderMotion.receiptFeed,
        );
        await show(motion, enabled: false);
        final paused = await pixels();
        await tester.pump(motion.duration * 0.3);
        expect(listEquals(await pixels(), paused), isTrue);
        await show(motion, reduced: true);
        final mark = await pixels();
        // The half-opacity edges of the olive wallet define its visible width.
        final columns = <int>{
          for (var i = 0; i < mark.length; i += 4)
            if (mark[i + 1] >= 50) (i ~/ 4) % 100,
        }.toList()..sort();
        expect(columns.first, closeTo(99 - columns.last, 1));
        expect(hasInk(mark, 0xd6, 0x4c, 0x24), isTrue);
        expect(hasInk(mark, 0x4f, 0x63, 0x38), isTrue);
        if (still != null) expect(listEquals(still, mark), isTrue);
        still = mark;
        await tester.pump(motion.duration * 0.35);
        expect(listEquals(await pixels(), mark), isTrue);
      }
    },
  );
}
