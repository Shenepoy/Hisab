import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/services/permission_service.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/wizard_step_enter.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';

import '../../settings/widgets/apply_setting.dart';
import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../domain/field_span.dart';
import '../domain/installed_app.dart';
import '../domain/sender_rule.dart';
import '../domain/transaction_intent.dart';
import '../providers/scanner_providers.dart';
import '../services/notification_bridge.dart';
import '../services/pattern_from_spans.dart';
import '../services/sender_word_filters.dart';
import '../services/transaction_parser.dart';
import '../utils/default_scanner_filters.dart';
import '../utils/sample_notifications.dart';
import '../utils/suggested_apps.dart';
import 'setup/steps/ai_step.dart';
import 'setup/steps/apps_step.dart';
import 'setup/steps/destination_step.dart';
import 'setup/steps/done_step.dart';
import 'setup/steps/explain_step.dart';
import 'setup/steps/filters_step.dart';
import 'setup/steps/permission_step.dart';
import 'setup/steps/teach_step.dart';

const _uuid = Uuid();

/// Full setup wizard: privacy → permission → apps → teach → destination → AI.
///
/// This page owns the wizard state; each step is a stateless widget under
/// `setup/steps/`.
class ScannerSetupPage extends ConsumerStatefulWidget {
  const ScannerSetupPage({super.key});

  @override
  ConsumerState<ScannerSetupPage> createState() => _ScannerSetupPageState();
}

class _ScannerSetupPageState extends ConsumerState<ScannerSetupPage>
    with WidgetsBindingObserver {
  int _step = 0;
  bool _listenerEnabled = false;
  bool _locationEnabled = true;
  bool _locationGranted = false;
  bool _checkingLocation = false;
  bool _checking = false;
  String? _permissionError;
  bool _finishing = false;
  String? _finishError;
  final Set<String> _selectedPackages = {};
  final Map<String, String> _labels = {};
  List<InstalledApp> _installed = const [];
  String _appQuery = '';
  String _sampleBody = scannerSampleNotificationEn;
  List<FieldSpan> _spans = const [];
  ScannerTransactionIntent _intent = ScannerTransactionIntent.expense;
  String? _groupId;
  bool _categorize = true;
  String _aiMode = 'off';
  final Set<String> _bankNames = {};
  final Set<String> _blockWords = {...defaultScannerBlockWords};

  static const _stepCount = 8;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (scannerAvailable) {
      _checkListener();
      _checkLocationPermission();
      _loadInstalled();
    }
    _prefill();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _step == 1) {
      unawaited(_checkListener());
      unawaited(_checkLocationPermission());
    }
  }

  void _prefill() {
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings != null) {
      _categorize =
          settings.controller.get(scannerCategorizeEnabledSettingDef) == true;
      _aiMode =
          settings.controller.get(scannerAiModeSettingDef) as String? ?? 'off';
      _locationEnabled =
          settings.controller.get(scannerLocationEnabledSettingDef) != false;
      final gid =
          settings.controller.get(scannerDefaultGroupIdSettingDef) as String?;
      if (gid != null && gid.isNotEmpty) _groupId = gid;
    }
    _useSample(_sampleBody);
  }

  void _useSample(String body) {
    _sampleBody = body;
    _spans = TransactionParser.parse(body).fieldSpans;
    _intent = TransactionParser.inferIntent(body);
  }

  Future<void> _checkLocationPermission() async {
    if (!scannerAvailable || !mounted || _checkingLocation) return;
    setState(() => _checkingLocation = true);
    try {
      final granted =
          await PermissionService.isTransactionScannerLocationGranted();
      if (!mounted) return;
      setState(() => _locationGranted = granted);
    } catch (error, stackTrace) {
      Log.warning(
        'Scanner location permission check failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) setState(() => _locationGranted = false);
    } finally {
      if (mounted) setState(() => _checkingLocation = false);
    }
  }

  Future<void> _requestLocationPermission() async {
    if (!mounted || !scannerAvailable || _checkingLocation) return;
    setState(() => _checkingLocation = true);
    try {
      final granted =
          await PermissionService.requestTransactionScannerLocationPermission(
            context,
          );
      if (!mounted) return;
      setState(() {
        _locationGranted = granted;
        _locationEnabled = granted;
      });
    } catch (error, stackTrace) {
      Log.warning(
        'Scanner location permission request failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) setState(() => _locationGranted = false);
    } finally {
      if (mounted) setState(() => _checkingLocation = false);
    }
  }

  Future<void> _loadInstalled() async {
    final apps = await NotificationBridge.listInstalledApps();
    if (!mounted) return;
    setState(() => _installed = apps);
    final existing = await ref.read(scannerRepositoryProvider).getSenderRules();
    if (!mounted) return;
    if (existing.isNotEmpty) {
      setState(() {
        for (final r in existing.where((e) => e.enabled)) {
          _selectedPackages.add(r.packageName);
          if (r.senderLabel != null) _labels[r.packageName] = r.senderLabel!;
        }
      });
    }
    final filters = await ref.read(scannerRepositoryProvider).getFilterRules();
    if (!mounted) return;
    final words = wordFiltersFromRules(filters);
    setState(() {
      if (words.bankNames.isNotEmpty) {
        _bankNames
          ..clear()
          ..addAll(words.bankNames);
      }
      if (words.blockWords.isNotEmpty) {
        _blockWords
          ..clear()
          ..addAll(words.blockWords);
      }
    });
  }

  Future<void> _checkListener() async {
    if (!scannerAvailable || !mounted || _checking) return;
    setState(() {
      _checking = true;
      _permissionError = null;
    });
    try {
      final enabled = await NotificationBridge.isListenerEnabled();
      if (!mounted) return;
      setState(() {
        _listenerEnabled = enabled;
        _checking = false;
      });
    } catch (error, stackTrace) {
      Log.warning(
        'Scanner permission check failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() {
        _checking = false;
        _permissionError = 'scanner_permission_check_failed'.tr();
      });
    }
  }

  Future<void> _requestListenerPermission() async {
    if (!mounted || !scannerAvailable) return;
    final openSettings = await showInfoSheet(
      context,
      title: 'scanner_permission_dialog_title'.tr(),
      content: 'scanner_permission_dialog_body'.tr(),
      primaryLabel: 'scanner_open_settings'.tr(),
      centerInFullViewport: false,
    );
    if (openSettings != true || !mounted) return;

    try {
      await NotificationBridge.openListenerSettings();
    } catch (error, stackTrace) {
      Log.warning(
        'Opening scanner permission settings failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() => _permissionError = 'scanner_permission_open_failed'.tr());
    }
  }

  Future<void> _finish() async {
    if (_finishing || !scannerAvailable) return;
    if (mounted) {
      setState(() {
        _finishing = true;
        _finishError = null;
      });
    }

    try {
      final settings = ref.read(hisabSettingsProvidersProvider);
      if (settings == null) {
        throw StateError('Hisab settings are unavailable');
      }
      final repo = ref.read(scannerRepositoryProvider);
      final now = DateTime.now();

      final existing = await repo.getSenderRules();
      final byPkg = {for (final r in existing) r.packageName: r};
      for (final pkg in _selectedPackages) {
        final prev = byPkg[pkg];
        final label =
            _labels[pkg] ??
            prev?.senderLabel ??
            _installed.where((a) => a.packageName == pkg).firstOrNull?.label ??
            suggestedScannerApps
                .where((a) => a.packageName == pkg)
                .firstOrNull
                ?.label;
        await repo.upsertSenderRule(
          SenderRule(
            id: prev?.id ?? _uuid.v4(),
            packageName: pkg,
            senderLabel: label,
            targetGroupId: prev?.targetGroupId,
            defaultIntent: prev?.defaultIntent,
            filterMode: prev?.filterMode ?? SenderFilterMode.all,
            notes: prev?.notes,
            matchCount: prev?.matchCount ?? 0,
            createdAt: prev?.createdAt ?? now,
          ),
        );
      }
      for (final prev in existing) {
        if (!_selectedPackages.contains(prev.packageName)) {
          await repo.deleteSenderRule(prev.id);
        }
      }

      for (final pkg in _selectedPackages) {
        await replacePlainWordFilters(
          repo: repo,
          packageName: pkg,
          allowWords: isMessagingScannerPackage(pkg) ? _bankNames : null,
          blockWords: _blockWords,
          now: now,
        );
      }

      final taught = patternFromSpans(
        id: 'taught_user',
        name: 'scanner_pattern_taught',
        senderMatch: _selectedPackages.length == 1
            ? _selectedPackages.first
            : '*',
        body: _sampleBody,
        spans: _spans,
        intent: _intent,
        createdAt: now,
      );
      if (taught != null) {
        await repo.upsertPattern(taught.copyWith(sampleText: _sampleBody));
      }

      await applySetting(ref, settings, scannerEnabledSettingDef, true);
      var locationGranted = _locationGranted;
      if (_locationEnabled && !locationGranted) {
        if (!mounted) return;
        locationGranted =
            await PermissionService.requestTransactionScannerLocationPermission(
              context,
            );
      }
      if (!mounted) return;
      await applySetting(
        ref,
        settings,
        scannerLocationEnabledSettingDef,
        _locationEnabled && locationGranted,
      );
      await applySetting(ref, settings, scannerSetupCompletedSettingDef, true);
      await applySetting(
        ref,
        settings,
        scannerCategorizeEnabledSettingDef,
        _categorize,
      );
      await applySetting(ref, settings, scannerAiModeSettingDef, _aiMode);
      if (_groupId != null) {
        await applySetting(
          ref,
          settings,
          scannerDefaultGroupIdSettingDef,
          _groupId!,
        );
      }
      await NotificationBridge.setEnabled(true);
      await NotificationBridge.setLocationEnabled(
        _locationEnabled && locationGranted,
      );
      await ref.read(scannerControllerProvider).syncSendersToNative();
      if (mounted) popOrGo(context, RoutePaths.scanner);
    } catch (error, stackTrace) {
      Log.warning(
        'Scanner setup completion failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() => _finishError = 'scanner_setup_finish_failed'.tr());
      }
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (!scannerAvailable) {
      return NavBackScope(
        parentPath: RoutePaths.scanner,
        currentPath: RoutePaths.scannerSetup,
        child: SafaehContentAlignedPage(
          builder: (context, contentAreaWidth) => Scaffold(
            appBar: SafaehContentAlignedAppBar.forContentArea(
              context,
              contentAreaWidth: contentAreaWidth,
              leading: const NavBackButton(parentPath: RoutePaths.scanner),
              title: Text('scanner_setup_title'.tr()),
            ),
            body: SafaehContentBand(
              railAware: true,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: UnsupportedScannerStep(
                  onClose: () => popOrGo(context, RoutePaths.scanner),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return NavBackScope(
      parentPath: RoutePaths.scanner,
      currentPath: RoutePaths.scannerSetup,
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: const NavBackButton(parentPath: RoutePaths.scanner),
            title: Text('scanner_setup_title'.tr()),
          ),
          body: SafaehContentBand(
            railAware: true,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: List.generate(_stepCount, (i) {
                      final active = i <= _step;
                      return Expanded(
                        child: Container(
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: active
                                ? colorScheme.primary
                                : colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 24),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: WizardStepEnter(
                        key: ValueKey(_step),
                        child: _buildStep(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep(BuildContext context) {
    switch (_step) {
      case 0:
        return ExplainStep(onNext: () => setState(() => _step = 1));
      case 1:
        return PermissionStep(
          listenerEnabled: _listenerEnabled,
          locationEnabled: _locationEnabled,
          locationGranted: _locationGranted,
          checkingLocation: _checkingLocation,
          checking: _checking,
          permissionError: _permissionError,
          onRequestPermission: () => unawaited(_requestListenerPermission()),
          onCheckAgain: _checkListener,
          onRequestLocation: () => unawaited(_requestLocationPermission()),
          onLocationChanged: (value) =>
              setState(() => _locationEnabled = value),
          onNext: () async {
            await _checkListener();
            if (_listenerEnabled && mounted) setState(() => _step = 2);
          },
        );
      case 2:
        return AppsStep(
          installed: _installed,
          selected: _selectedPackages,
          query: _appQuery,
          onQuery: (q) => setState(() => _appQuery = q),
          onToggle: (pkg, label) {
            setState(() {
              if (_selectedPackages.contains(pkg)) {
                _selectedPackages.remove(pkg);
              } else {
                _selectedPackages.add(pkg);
                _labels[pkg] = label;
              }
            });
          },
          onAddCustom: (pkg, label) {
            setState(() {
              _selectedPackages.add(pkg);
              if (label.isNotEmpty) _labels[pkg] = label;
            });
          },
          onNext: _selectedPackages.isEmpty
              ? null
              : () => setState(() => _step = 3),
        );
      case 3:
        return FiltersStep(
          showBankNames: _selectedPackages.any(isMessagingScannerPackage),
          bankNames: _bankNames,
          blockWords: _blockWords,
          onBankNames: (names) => setState(() {
            _bankNames
              ..clear()
              ..addAll(names);
          }),
          onBlockWords: (words) => setState(() {
            _blockWords
              ..clear()
              ..addAll(words);
          }),
          onNext: () => setState(() => _step = 4),
        );
      case 4:
        return TeachStep(
          body: _sampleBody,
          spans: _spans,
          intent: _intent,
          onIntent: (value) => setState(() => _intent = value),
          onUseSample: (body) => setState(() => _useSample(body)),
          onSpans: (s) => setState(() => _spans = s),
          onSkip: () => setState(() => _step = 5),
          onNext: () => setState(() => _step = 5),
        );
      case 5:
        return DestinationStep(
          selectedId: _groupId,
          onSelected: (id) => setState(() => _groupId = id),
          onCreatePersonal: () => unawaited(_createPersonalDestination()),
          onNext: _groupId == null ? null : () => setState(() => _step = 6),
        );
      case 6:
        return AiStep(
          categorize: _categorize,
          aiMode: _aiMode,
          onCategorize: (v) => setState(() => _categorize = v),
          onAiMode: (v) => setState(() => _aiMode = v),
          onNext: () => setState(() => _step = 7),
        );
      default:
        return DoneStep(
          onFinish: _finish,
          finishing: _finishing,
          error: _finishError,
        );
    }
  }

  Future<void> _createPersonalDestination() async {
    final createdId = await context.push<String>(
      RoutePaths.groupCreatePersonalForResult(),
    );
    if (!mounted || createdId == null || createdId.isEmpty) return;
    setState(() => _groupId = createdId);
  }
}
