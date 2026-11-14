import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/update/apk_installer.dart';
import 'package:hisab/core/update/app_update_app_bar_button.dart';
import 'package:hisab/core/update/app_update_controller.dart';
import 'package:hisab/core/update/app_update_models.dart';
import 'package:hisab/core/update/app_update_providers.dart';
import 'package:hisab/core/update/app_update_sheet.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedSource implements AppUpdateSource {
  _FixedSource(this.offer);

  final AppUpdateOffer? offer;
  int startCount = 0;
  AppUpdateKind? lastStartedKind;

  @override
  Future<AppUpdateOffer?> check({
    required String installedVersion,
    required int installedBuild,
    required String installedPackage,
    required List<String> supportedAbis,
  }) async {
    return offer;
  }

  @override
  Future<void> start(
    AppUpdateOffer offer, {
    required void Function(AppUpdateState state) emit,
    required AppUpdateState current,
    required String installedPackage,
  }) async {
    startCount += 1;
    lastStartedKind = offer.kind;
  }

  @override
  Future<void> complete(AppUpdateState current) async {}

  @override
  Future<String?> readyApkPath(AppUpdateOffer offer) async => null;

  @override
  Future<void> discardCached() async {}
}

class _SilentInstaller extends ApkInstaller {
  @override
  Future<List<String>> supportedAbis() async => const ['arm64-v8a'];
}

class _ConstAssetLoader extends AssetLoader {
  const _ConstAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    return const {
      'update_available_action': 'Update available',
      'update_download_progress': '{percent}% downloaded',
      'update_now': 'Update Now',
      'update_dialog_title': 'Update',
      'update_version_available': 'Version {version} is available',
      'update_release_notes': 'Release notes',
      'checking_for_updates': 'Checking for updates',
      'no_update_available': 'No update available',
      'update_failed': 'Update failed',
      'update_verifying': 'Verifying update',
      'update_install': 'Install',
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(apkInstallChannelName), (
          call,
        ) async {
          if (call.method == 'supportedAbis') {
            return <String>['arm64-v8a'];
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(apkInstallChannelName),
          null,
        );
  });

  Future<void> pumpLocalized(
    WidgetTester tester, {
    required AppUpdateController controller,
    required Widget child,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appUpdateControllerProvider.overrideWith(() => controller)],
        child: EasyLocalization(
          path: 'unused',
          assetLoader: const _ConstAssetLoader(),
          supportedLocales: const [Locale('en')],
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('en'),
          useFallbackTranslations: true,
          child: MaterialApp(home: Scaffold(body: child)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  AppUpdateController controllerFor(_FixedSource source) {
    return AppUpdateController(
      source: source,
      installer: _SilentInstaller(),
      autoCheck: false,
      packageInfo: () async => PackageInfo(
        appName: 'Hisab',
        packageName: 'com.shenepoy.hisab',
        version: '1.0.0',
        buildNumber: '1',
      ),
    );
  }

  testWidgets('hides the action when the app is current', (tester) async {
    final controller = controllerFor(_FixedSource(null));
    await pumpLocalized(
      tester,
      controller: controller,
      child: const AppUpdateAppBarButton(),
    );
    expect(find.byIcon(Icons.system_update_alt), findsNothing);
  });

  testWidgets('shows the action when an update is available', (tester) async {
    final source = _FixedSource(
      const AppUpdateOffer(kind: AppUpdateKind.githubApk, version: '1.2.4'),
    );
    final controller = controllerFor(source);
    await pumpLocalized(
      tester,
      controller: controller,
      child: const AppUpdateAppBarButton(),
    );
    await controller.check();
    await tester.pump();
    expect(find.byIcon(Icons.system_update_alt), findsOneWidget);
    expect(find.byType(IconButton), findsOneWidget);
  });

  testWidgets('suppresses the action during selection mode', (tester) async {
    final controller = controllerFor(
      _FixedSource(
        const AppUpdateOffer(kind: AppUpdateKind.githubApk, version: '1.2.4'),
      ),
    );
    await pumpLocalized(
      tester,
      controller: controller,
      child: const AppUpdateAppBarButton(visible: false),
    );
    await controller.check();
    await tester.pump();
    expect(find.byIcon(Icons.system_update_alt), findsNothing);
  });

  Future<void> expectSheetStarts(
    WidgetTester tester,
    AppUpdateKind kind,
  ) async {
    final source = _FixedSource(AppUpdateOffer(kind: kind, version: '2.0.0'));
    final controller = controllerFor(source);
    await pumpLocalized(
      tester,
      controller: controller,
      child: const AppUpdateSheetBody(),
    );
    await controller.check();
    await tester.pump();
    expect(find.byType(FilledButton), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(source.startCount, 1);
    expect(source.lastStartedKind, kind);
  }

  testWidgets('sheet routes a FOSS GitHub update tap', (tester) async {
    await expectSheetStarts(tester, AppUpdateKind.githubApk);
  });

  testWidgets('sheet routes a Play flexible update tap', (tester) async {
    await expectSheetStarts(tester, AppUpdateKind.playFlexible);
  });

  testWidgets('sheet routes an iOS store update tap', (tester) async {
    await expectSheetStarts(tester, AppUpdateKind.iosStore);
  });
}
