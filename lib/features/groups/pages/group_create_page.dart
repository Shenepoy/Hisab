import 'package:currency_picker/currency_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/celebration/celebration_controller.dart';
import '../../../core/celebration/celebration_kind.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/repository/repository_providers.dart';
import '../../../core/navigation/decorative_route.dart';
import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/navigation/route_transition_ready.dart';
import '../../../core/platform/ui_perf.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../../../core/theme/theme_config.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/currency_helpers.dart';
import '../../../core/utils/form_validators.dart';
import '../../../core/utils/run_guarded_async.dart';
import '../../../core/widgets/participant_avatar.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/toast.dart';
import '../../../core/widgets/wizard_step_enter.dart';
import '../../../domain/domain.dart';
import '../../billing/providers/billing_gate_provider.dart';
import '../../billing/widgets/billing_plus_card.dart';
import '../../settings/account_mode_actions.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';

import '../utils/group_icon_utils.dart';
import '../widgets/group_color_picker.dart';
import '../widgets/settlement_method_picker.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Wizard entry point (keeps the same class name for router compatibility)
// ─────────────────────────────────────────────────────────────────────────────

/// Maps a create-wizard location path to a step index, or null if unmatched.
@visibleForTesting
int? groupCreateStepFromPath(String path, {required bool isPersonal}) {
  if (isPersonal) {
    if (path == RoutePaths.groupCreatePersonalDetails) return 0;
    if (path == RoutePaths.groupCreatePersonalStyle) return 1;
    if (path == RoutePaths.groupCreatePersonalReview) return 2;
    if (path == RoutePaths.groupCreatePersonal) return 0;
    return null;
  }
  if (path == RoutePaths.groupCreateDetails) return 0;
  if (path == RoutePaths.groupCreateParticipants) return 1;
  if (path == RoutePaths.groupCreateStyle) return 2;
  if (path == RoutePaths.groupCreateReview) return 3;
  if (path == RoutePaths.groupCreate) return 0;
  return null;
}

class GroupCreatePage extends ConsumerStatefulWidget {
  final bool isPersonal;
  final int initialStep;

  /// When true, return the created group ID to the caller instead of replacing
  /// the current route with the group detail page.
  ///
  /// This is used by embedded wizards (for example scanner setup) that need
  /// to keep their own state after creating a destination.
  final bool returnCreatedId;

  const GroupCreatePage({
    super.key,
    this.isPersonal = false,
    this.initialStep = 0,
    this.returnCreatedId = false,
  });

  @override
  ConsumerState<GroupCreatePage> createState() => _GroupCreatePageState();
}

/// Keeps a wizard step alive after first visit (FormState / WizardStepEnter).
class _KeepAliveStep extends StatefulWidget {
  const _KeepAliveStep({required this.child});

  final Widget child;

  @override
  State<_KeepAliveStep> createState() => _KeepAliveStepState();
}

class _KeepAliveStepState extends State<_KeepAliveStep>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

const _draftOwnerId = '__owner__';

enum _DraftRowAction { addChild, editCount, remove }

/// A participant row while the create wizard is still unsaved.
///
/// Keeping the parent relationship in the draft makes the setup screen match
/// the People directory. The repository still receives the same flat ordered
/// participant list, then the relationships are applied once the real IDs
/// exist.
class _DraftPerson {
  final String id;
  final String name;
  final String? parentId;
  final int unnamedDependentCount;

  const _DraftPerson({
    required this.id,
    required this.name,
    this.parentId,
    this.unnamedDependentCount = 0,
  });

  _DraftPerson copyWith({
    String? name,
    String? parentId,
    bool clearParentId = false,
    int? unnamedDependentCount,
  }) {
    return _DraftPerson(
      id: id,
      name: name ?? this.name,
      parentId: clearParentId ? null : (parentId ?? this.parentId),
      unnamedDependentCount:
          unnamedDependentCount ?? this.unnamedDependentCount,
    );
  }
}

class _GroupCreatePageState extends ConsumerState<GroupCreatePage>
    with RouteTransitionReady {
  static const _kIndicatorActiveWidth = 28.0;
  static const _kIndicatorInactiveWidth = 8.0;

  int get _pageCount => widget.isPersonal ? 3 : 4;

  Duration get _pageAnimDuration =>
      UiPerf.preferInstantShellTabs ? Duration.zero : AppMotion.page;

  late final PageController _pageController;
  int _currentPage = 0;

  // ── Step 1 state ──
  final _nameFormKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _nameFocusNode = FocusNode();
  final _budgetController = TextEditingController();
  final _budgetFocusNode = FocusNode();
  late Currency _selectedCurrency;

  // ── Step 2 state ──
  final _participantController = TextEditingController();
  final _participantFocusNode = FocusNode();
  int _draftIdSeed = 0;
  int _ownerUnnamedDependentCount = 0;

  /// Prevents the Add button from stealing focus from the name field.
  late final FocusNode _addParticipantButtonFocusNode;
  final List<_DraftPerson> _draftPeople = [];

  // ── Step 3 state ──
  String? _selectedIcon;
  Color _selectedColor = groupColors.first;

  // ── Group settings (group create only; not personal) ──
  SettlementMethod _settlementMethod = SettlementMethod.pairwise;

  /// `null` = owner is treasurer; otherwise a name from [_draftPeople].
  String? _treasurerParticipantName;
  bool _allowMemberAddExpense = true;
  bool _allowMemberChangeSettings = true;
  bool _allowExpenseAsOtherParticipant = true;
  bool _allowMemberSettleForOthers = false;
  bool _householdCountingEnabled = false;

  // ── Step 4 state ──
  bool _saving = false;

  String _decorativePathForPage(int page) {
    if (widget.isPersonal) {
      switch (page.clamp(0, _pageCount - 1)) {
        case 1:
          return RoutePaths.groupCreatePersonalStyle;
        case 2:
          return RoutePaths.groupCreatePersonalReview;
        case 0:
        default:
          return RoutePaths.groupCreatePersonalDetails;
      }
    }
    switch (page.clamp(0, _pageCount - 1)) {
      case 1:
        return RoutePaths.groupCreateParticipants;
      case 2:
        return RoutePaths.groupCreateStyle;
      case 3:
        return RoutePaths.groupCreateReview;
      case 0:
      default:
        return RoutePaths.groupCreateDetails;
    }
  }

  /// Address bar only — canonical route stays [RoutePaths.groupCreate] /
  /// [RoutePaths.groupCreatePersonal] so this [State] is not recreated per step.
  void _syncDecorativeUrlToPage(int page) {
    syncDecorativeRoutePath(context, _decorativePathForPage(page));
  }

  int _resolveInitialStep() {
    // Prefer browser path on web so reload / remount stays aligned with the
    // decorative step URL even if GoRouter still matched the canonical route.
    final browserPath = webVisibleAppRoutePath();
    if (browserPath != null) {
      final fromPath = groupCreateStepFromPath(
        browserPath,
        isPersonal: widget.isPersonal,
      );
      if (fromPath != null) return fromPath.clamp(0, _pageCount - 1);
    }
    return widget.initialStep.clamp(0, _pageCount - 1);
  }

  @override
  void initState() {
    super.initState();
    _currentPage = _resolveInitialStep();
    _pageController = PageController(initialPage: _currentPage);
    _selectedCurrency = CurrencyHelpers.defaultCurrency();
    _addParticipantButtonFocusNode = FocusNode(canRequestFocus: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncDecorativeUrlToPage(_currentPage);
      seedParentHistoryForBrowserBack(
        context: context,
        parentPath: RoutePaths.home,
        currentPath: _decorativePathForPage(_currentPage),
      );
      ensureRouteReady(context);
    });
  }

  @override
  void didUpdateWidget(covariant GroupCreatePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final targetPage = widget.initialStep.clamp(0, _pageCount - 1);
    if (oldWidget.initialStep != widget.initialStep &&
        targetPage != _currentPage) {
      _currentPage = targetPage;
      _pageController.jumpToPage(targetPage);
    }
  }

  @override
  void dispose() {
    disposeRouteReady();
    _pageController.dispose();
    _nameController.dispose();
    _nameFocusNode.dispose();
    _budgetController.dispose();
    _budgetFocusNode.dispose();
    _participantController.dispose();
    _participantFocusNode.dispose();
    _addParticipantButtonFocusNode.dispose();
    super.dispose();
  }

  Widget _stepForIndex(BuildContext context, int index) {
    if (widget.isPersonal) {
      return switch (index) {
        0 => _buildStep1NameCurrency(context),
        1 => _buildStep3IconColor(context),
        _ => _buildStep4Summary(context),
      };
    }
    return switch (index) {
      0 => _buildStep1NameCurrency(context),
      1 => _buildStep2Participants(context),
      2 => _buildStep3IconColor(context),
      _ => _buildStep4Summary(context),
    };
  }

  // ── Navigation ──────────────────────────────────────────────────────────

  void _animateToPage(int page) {
    if (_pageAnimDuration == Duration.zero) {
      _pageController.jumpToPage(page);
    } else {
      _pageController.animateToPage(
        page,
        duration: _pageAnimDuration,
        curve: AppMotion.enterCurve,
      );
    }
  }

  void _goNext() {
    if (_currentPage == 0) {
      // Unfocus both step-0 fields so the keyboard reliably dismisses.
      _nameFocusNode.unfocus();
      _budgetFocusNode.unfocus();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    // Validate before advancing from step 1
    if (_currentPage == 0 &&
        (_nameFormKey.currentState?.validate() ?? false) != true) {
      return;
    }
    if (_currentPage < _pageCount - 1) {
      if (_pageAnimDuration == Duration.zero) {
        _pageController.jumpToPage(_currentPage + 1);
      } else {
        _pageController.nextPage(
          duration: _pageAnimDuration,
          curve: AppMotion.enterCurve,
        );
      }
    }
  }

  void _goBack() {
    if (_currentPage > 0) {
      FocusManager.instance.primaryFocus?.unfocus();
      _nameFocusNode.unfocus();
      _budgetFocusNode.unfocus();
      _participantFocusNode.unfocus();
      if (_pageAnimDuration == Duration.zero) {
        _pageController.jumpToPage(_currentPage - 1);
      } else {
        _pageController.previousPage(
          duration: _pageAnimDuration,
          curve: AppMotion.enterCurve,
        );
      }
    } else {
      popOrGo(context, RoutePaths.home);
    }
  }

  // ── Participant helpers ─────────────────────────────────────────────────

  List<_DraftPerson> _flattenDraftPeople() {
    final childrenByParent = <String?, List<_DraftPerson>>{};
    for (final person in _draftPeople) {
      childrenByParent.putIfAbsent(person.parentId, () => []).add(person);
    }
    for (final people in childrenByParent.values) {
      people.sort(
        (a, b) => _draftPeople.indexOf(a).compareTo(_draftPeople.indexOf(b)),
      );
    }
    final result = <_DraftPerson>[];
    final visited = <String>{};

    void addChildren(String? parentId) {
      for (final person
          in childrenByParent[parentId] ?? const <_DraftPerson>[]) {
        if (!visited.add(person.id)) continue;
        result.add(person);
        addChildren(person.id);
      }
    }

    // The owner is a synthetic root in the draft, so show their branch first
    // just as the directory editor does, followed by standalone roots.
    addChildren(_draftOwnerId);
    addChildren(null);
    // Keep malformed drafts visible rather than silently dropping a row.
    for (final person in _draftPeople) {
      if (visited.add(person.id)) result.add(person);
    }
    return result;
  }

  List<_DraftPerson> _draftChildren(String parentId) => _draftPeople
      .where((person) => person.parentId == parentId)
      .toList(growable: false);

  int get _draftHouseholdPeopleCount =>
      1 +
      _draftPeople.length +
      (_householdCountingEnabled
          ? _ownerUnnamedDependentCount +
                _draftPeople.fold<int>(
                  0,
                  (sum, person) => sum + person.unnamedDependentCount,
                )
          : 0);

  String _householdPeopleLabel(int count) => count == 1
      ? 'household_one_person'.tr()
      : 'household_people_count'.tr(namedArgs: {'count': '$count'});

  String _householdDirectPeopleLabel(int count) => count == 1
      ? 'household_one_person_represented'.tr()
      : 'household_direct_people_count'.tr(namedArgs: {'count': '$count'});

  Future<void> _addParticipant() async {
    final name = _participantController.text.trim();
    if (FormValidators.participantName(name) != null) return;
    if (!await confirmPlusGatedMutation(
      context,
      ref,
      action: PlusGateAction.addPerson,
      currentPeople: _draftHouseholdPeopleCount,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _draftPeople.add(_DraftPerson(id: 'draft_${_draftIdSeed++}', name: name));
      _participantController.clear();
    });
    // Re-focus after rebuild so Add / Done does not leave the field unfocused.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _participantFocusNode.requestFocus();
    });
  }

  Future<void> _addDraftChild(_DraftPerson parent) async {
    final name = await showTextInputSheet(
      context,
      title: 'add_dependent'.tr(),
      hint: 'participant_name'.tr(),
      maxLength: FormValidators.participantNameMax,
      centerInFullViewport: true,
    );
    if (!mounted || name == null) return;
    final trimmed = name.trim();
    if (FormValidators.participantName(trimmed) != null) return;
    if (!await confirmPlusGatedMutation(
      context,
      ref,
      action: PlusGateAction.addPerson,
      currentPeople: _draftHouseholdPeopleCount,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _draftPeople.add(
        _DraftPerson(
          id: 'draft_${_draftIdSeed++}',
          name: trimmed,
          parentId: parent.id,
        ),
      );
    });
  }

  Future<void> _editDraftCount({required String? personId}) async {
    final current = personId == null
        ? _ownerUnnamedDependentCount
        : _draftPeople
              .firstWhere((person) => person.id == personId)
              .unnamedDependentCount;
    final value = await showTextInputSheet(
      context,
      title: 'unnamed_dependents'.tr(),
      hint: 'unnamed_dependents_hint'.tr(),
      initialValue: '$current',
      centerInFullViewport: true,
    );
    if (!mounted || value == null) return;
    final count = int.tryParse(value.trim());
    if (count == null || count < 0 || count > 999) {
      context.showToast('household_invalid_count'.tr());
      return;
    }
    setState(() {
      if (personId == null) {
        _ownerUnnamedDependentCount = count;
      } else {
        final index = _draftPeople.indexWhere(
          (person) => person.id == personId,
        );
        if (index >= 0) {
          _draftPeople[index] = _draftPeople[index].copyWith(
            unnamedDependentCount: count,
          );
        }
      }
    });
  }

  void _removeDraftPerson(_DraftPerson person) {
    final branchIds = <String>{person.id};
    var changed = true;
    while (changed) {
      changed = false;
      for (final candidate in _draftPeople) {
        if (candidate.parentId != null &&
            branchIds.contains(candidate.parentId) &&
            branchIds.add(candidate.id)) {
          changed = true;
        }
      }
    }
    setState(() {
      _draftPeople.removeWhere((candidate) => branchIds.contains(candidate.id));
    });
  }

  // ── Create ──────────────────────────────────────────────────────────────

  int? _budgetAmountCentsFromField() {
    final trimmed = _budgetController.text.trim();
    if (trimmed.isEmpty) return null;
    final value = int.tryParse(trimmed.replaceAll(',', ''));
    if (value == null || value < 0) return null;
    final decimals =
        CurrencyHelpers.fromCode(_selectedCurrency.code)?.decimalDigits ?? 2;
    final divisor = CurrencyHelpers.divisorForDecimalDigits(decimals);
    return value * divisor;
  }

  Future<void> _createGroup() async {
    if (_saving) return;
    final settings = ref.read(hisabSettingsProvidersProvider);
    if (settings == null) {
      if (ref.read(authServiceProvider).isDeviceGuest) {
        if (mounted) context.showToast('guest_cannot_create_group'.tr());
        return;
      }
    } else if (!await AccountModeActions.ensureRegistered(
      context,
      ref,
      settings,
    )) {
      if (mounted) context.showToast('guest_cannot_create_group'.tr());
      return;
    }
    if (!mounted) return;
    final orderedDraftPeople = _flattenDraftPeople();
    final name = _nameController.text.trim();
    if (FormValidators.groupName(name) != null) {
      // Jump back to name step if somehow invalid on create.
      if (_currentPage != 0) {
        _pageController.jumpToPage(0);
        setState(() => _currentPage = 0);
      }
      _nameFormKey.currentState?.validate();
      return;
    }
    if (!await confirmPlusGatedMutation(
      context,
      ref,
      action: PlusGateAction.createGroup,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final currencyCode = _selectedCurrency.code;
      final repo = ref.read(groupRepositoryProvider);
      final budgetAmountCents = widget.isPersonal
          ? _budgetAmountCentsFromField()
          : null;
      final id = await runGuardedAsync<String>(
        repo.create(
          name,
          currencyCode,
          icon: _selectedIcon,
          color: _selectedColor.toARGB32(),
          initialParticipants: widget.isPersonal
              ? []
              : orderedDraftPeople.map((person) => person.name).toList(),
          isPersonal: widget.isPersonal,
          budgetAmountCents: budgetAmountCents,
          settlementMethod: widget.isPersonal
              ? SettlementMethod.greedy
              : _settlementMethod,
          treasurerInitialParticipantName: widget.isPersonal
              ? null
              : (_settlementMethod == SettlementMethod.treasurer
                    ? _treasurerParticipantName
                    : null),
          allowMemberAddExpense: widget.isPersonal
              ? true
              : _allowMemberAddExpense,
          allowMemberChangeSettings: widget.isPersonal
              ? true
              : _allowMemberChangeSettings,
          allowExpenseAsOtherParticipant: widget.isPersonal
              ? true
              : _allowExpenseAsOtherParticipant,
          allowMemberSettleForOthers: widget.isPersonal
              ? false
              : _allowMemberSettleForOthers,
          householdCountingEnabled: widget.isPersonal
              ? false
              : _householdCountingEnabled,
        ),
        'Group create failed',
        context: context,
        errorToastMessage: 'create_group_failed'.tr(),
        ref: ref,
      );
      if (id == null) return;
      // Keep the directory tree even when household counting is switched off
      // at the end of setup. The group flag controls calculations; the
      // participant relationships remain available if the owner enables it
      // later from People/settings.
      if (!widget.isPersonal) {
        final participants =
            (await ref.read(participantRepositoryProvider).getByGroupId(id))
                .toList()
              ..sort((a, b) => a.order.compareTo(b.order));
        if (participants.isNotEmpty) {
          final owner = participants.first;
          final participantByDraftId = <String, String>{
            _draftOwnerId: owner.id,
          };
          for (
            var i = 0;
            i < orderedDraftPeople.length && i + 1 < participants.length;
            i++
          ) {
            participantByDraftId[orderedDraftPeople[i].id] =
                participants[i + 1].id;
          }
          final participantRepo = ref.read(participantRepositoryProvider);
          await participantRepo.update(
            owner.copyWith(unnamedDependentCount: _ownerUnnamedDependentCount),
          );
          for (final person in orderedDraftPeople) {
            final participantId = participantByDraftId[person.id];
            if (participantId == null) continue;
            final participant = participants.firstWhere(
              (candidate) => candidate.id == participantId,
            );
            final parentId = person.parentId == null
                ? null
                : participantByDraftId[person.parentId] ?? owner.id;
            await participantRepo.update(
              participant.copyWith(
                parentParticipantId: parentId,
                unnamedDependentCount: person.unnamedDependentCount,
                clearParentParticipantId: parentId == null,
              ),
            );
          }
        }
      }
      Log.info(
        'Group created via wizard: id=$id name="$name" currency=$currencyCode participants=${orderedDraftPeople.length + 1}',
      );
      try {
        await TelemetryService.sendEvent('group_created', {
          'groupId': id,
          'currencyCode': currencyCode,
          'participantCount': orderedDraftPeople.length + 1,
          'hasIcon': _selectedIcon != null,
        }, enabled: ref.read(telemetryEnabledProvider));
      } catch (e) {
        Log.debug('Telemetry group_created failed', error: e);
      }
      await fireCelebration(
        ref,
        widget.isPersonal
            ? CelebrationKind.newPersonalList
            : CelebrationKind.newGroup,
        dedupeKey: CelebrationKeys.groupCreated(id),
      );
      if (mounted) {
        if (widget.returnCreatedId) {
          Navigator.of(context).pop<String>(id);
        } else {
          context.go(RoutePaths.groupDetail(id));
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _formPanel({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: SafaehAccentSurfaces.flatPanel(Theme.of(context).colorScheme),
      child: child,
    );
  }

  Widget _stepTitleBlock({
    required String titleKey,
    required String subtitleKey,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titleKey.tr(),
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: ThemeConfig.spacingS),
        Text(
          subtitleKey.tr(),
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    ensureRouteReady(context);
    final colorScheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, layoutConstraints) {
        return PopScope(
          canPop: _currentPage == 0 && routerCanPop(context),
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            if (_currentPage > 0) {
              _goBack();
            } else {
              popOrGo(context, RoutePaths.home);
            }
          },
          child: Scaffold(
            // Keep fields above the keyboard on mobile / mobile web.
            resizeToAvoidBottomInset: true,
            appBar: SafaehContentAlignedAppBar.forContentArea(
              context,
              contentAreaWidth: layoutConstraints.maxWidth,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: _goBack,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              ),
              title: Text(
                widget.isPersonal
                    ? 'create_personal'.tr()
                    : 'create_group'.tr(),
              ),
            ),
            body: !routeReady
                ? const SizedBox.shrink()
                : SafaehContentBand(
                    railAware: true,
                    child: SafeArea(
                      child: Column(
                        children: [
                          Expanded(
                            child: PageView.builder(
                              controller: _pageController,
                              itemCount: _pageCount,
                              physics: const NeverScrollableScrollPhysics(),
                              onPageChanged: (i) {
                                final fromPage = _currentPage;
                                setState(() => _currentPage = i);
                                _syncDecorativeUrlToPage(i);
                                // Clear focus after returning to step 0 so keyboard does not reopen.
                                if (i == 0 && fromPage > 0) {
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (!mounted) return;
                                    _nameFocusNode.unfocus();
                                    _budgetFocusNode.unfocus();
                                    FocusManager.instance.primaryFocus
                                        ?.unfocus();
                                  });
                                }
                              },
                              itemBuilder: (context, index) {
                                return _KeepAliveStep(
                                  child: _stepForIndex(context, index),
                                );
                              },
                            ),
                          ),
                          _buildPageIndicator(context),
                          _buildBottomBar(context, colorScheme),
                        ],
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }

  // ── Page indicator ──────────────────────────────────────────────────────

  Widget _buildPageIndicator(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ThemeConfig.spacingS),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(_pageCount, (index) {
          final isActive = index == _currentPage;
          return AnimatedContainer(
            duration: UiPerf.preferInstantShellTabs
                ? Duration.zero
                : ThemeConfig.animationShort,
            curve: AppMotion.enterCurve,
            margin: const EdgeInsets.symmetric(
              horizontal: ThemeConfig.spacingXS,
            ),
            width: isActive ? _kIndicatorActiveWidth : _kIndicatorInactiveWidth,
            height: isActive ? 8 : 7,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ThemeConfig.radiusS),
              color: isActive
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.55),
            ),
          );
        }),
      ),
    );
  }

  // ── Bottom navigation bar ───────────────────────────────────────────────

  Widget _buildBottomBar(BuildContext context, ColorScheme colorScheme) {
    final isLastPage = _currentPage == _pageCount - 1;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final decoration = UiPerf.preferCheapShadows
        ? BoxDecoration(
            color: scaffoldBg,
            border: Border(
              top: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.55),
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: colorScheme.shadow.withValues(alpha: 0.08),
                blurRadius: 2,
                offset: const Offset(0, -1),
              ),
            ],
          )
        : BoxDecoration(
            color: scaffoldBg,
            boxShadow: [
              BoxShadow(
                color: colorScheme.shadow.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          );

    return Container(
      padding: const EdgeInsets.all(ThemeConfig.spacingM),
      decoration: decoration,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Tooltip(
                message: _currentPage == 0 ? 'cancel'.tr() : 'wizard_back'.tr(),
                child: TextButton.icon(
                  onPressed: _goBack,
                  icon: const Icon(Icons.arrow_back),
                  label: Text(
                    _currentPage == 0 ? 'cancel'.tr() : 'wizard_back'.tr(),
                  ),
                ),
              ),
            ),
          ),
          Text(
            '${_currentPage + 1} / $_pageCount',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Tooltip(
                message: isLastPage
                    ? (widget.isPersonal
                          ? 'create_personal'.tr()
                          : 'create_group'.tr())
                    : 'wizard_next'.tr(),
                child: isLastPage
                    ? FilledButton.icon(
                        key: const Key('wizard_create_button'),
                        onPressed: _saving ? null : _createGroup,
                        icon: _saving
                            ? SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: Text(
                          widget.isPersonal
                              ? 'create_personal'.tr()
                              : 'create_group'.tr(),
                        ),
                      )
                    : FilledButton.icon(
                        key: const Key('wizard_next_button'),
                        onPressed: _goNext,
                        icon: const Icon(Icons.arrow_forward),
                        label: Text(
                          _currentPage == 1 && !widget.isPersonal
                              ? (_draftPeople.isEmpty
                                    ? 'wizard_skip'.tr()
                                    : 'wizard_next'.tr())
                              : 'wizard_next'.tr(),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // STEP 1 — Name & Currency
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildStep1NameCurrency(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final titleKey = widget.isPersonal
        ? 'wizard_step1_title_personal'
        : 'wizard_step1_title';
    final subtitleKey = widget.isPersonal
        ? 'wizard_step1_subtitle_personal'
        : 'wizard_step1_subtitle';

    // Dense permission rows on mobile web — shorter scroll, same hit targets
    // via SwitchListTile; full density on desktop/native.
    final denseSettings = UiPerf.isWebMobile;

    return WizardStepEnter(
      child: Form(
        key: _nameFormKey,
        child: FocusTraversalGroup(
          child: ListView(
            padding: const EdgeInsets.all(ThemeConfig.spacingM),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              const SizedBox(height: ThemeConfig.spacingM),
              _stepTitleBlock(titleKey: titleKey, subtitleKey: subtitleKey),
              const SizedBox(height: ThemeConfig.spacingXL),
              _formPanel(
                child: TextFormField(
                  key: const Key('wizard_name_field'),
                  controller: _nameController,
                  focusNode: _nameFocusNode,
                  decoration: InputDecoration(
                    labelText: (widget.isPersonal ? 'list_name' : 'group_name')
                        .tr(),
                    hintText: 'wizard_name_hint'.tr(),
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(
                      widget.isPersonal
                          ? Icons.person_outline
                          : Icons.group_outlined,
                    ),
                    counterText: '',
                  ),
                  validator: FormValidators.groupName,
                  maxLength: FormValidators.groupNameMax,
                  textInputAction: TextInputAction.next,
                  // Avoid setState-on-keystroke: step body includes heavy
                  // settings chrome (permissions) that must not rebuild per char.
                ),
              ),
              const SizedBox(height: ThemeConfig.spacingL),
              SafaehSectionHeader(label: 'currency'.tr()),
              const SizedBox(height: ThemeConfig.spacingM),
              _buildSelectableFlatRow(
                context,
                onTap: _openCurrencyPicker,
                child: Row(
                  children: [
                    Text(
                      CurrencyUtils.currencyToEmoji(_selectedCurrency),
                      style: const TextStyle(fontSize: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        CurrencyHelpers.displayLabel(_selectedCurrency),
                        style: theme.textTheme.bodyLarge,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(
                      Icons.arrow_drop_down,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              if (widget.isPersonal) ...[
                const SizedBox(height: ThemeConfig.spacingL),
                SafaehSectionHeader(label: 'my_budget'.tr()),
                const SizedBox(height: ThemeConfig.spacingM),
                _formPanel(
                  child: TextFormField(
                    key: const Key('wizard_budget_field'),
                    controller: _budgetController,
                    focusNode: _budgetFocusNode,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'budget_amount'.tr(),
                      hintText:
                          CurrencyHelpers.fromCode(_selectedCurrency.code)
                              ?.symbol ??
                          _selectedCurrency.code,
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(
                        Icons.account_balance_wallet_outlined,
                      ),
                    ),
                    textInputAction: TextInputAction.done,
                  ),
                ),
              ] else ...[
                // Isolate settings chrome so name/currency edits do not repaint it.
                RepaintBoundary(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: ThemeConfig.spacingL),
                      SafaehSectionHeader(label: 'settlement_method'.tr()),
                      const SizedBox(height: ThemeConfig.spacingM),
                      SettlementMethodPickerButton(
                        method: _settlementMethod,
                        onChanged: (method) {
                          setState(() {
                            _settlementMethod = method;
                            if (method != SettlementMethod.treasurer) {
                              _treasurerParticipantName = null;
                            } else {
                              _syncTreasurerSelection();
                            }
                          });
                        },
                      ),
                      const SizedBox(height: ThemeConfig.spacingM),
                      SettlementMethodGuideCard(
                        method: _settlementMethod,
                        showExample: false,
                      ),
                      if (_settlementMethod == SettlementMethod.treasurer) ...[
                        const SizedBox(height: ThemeConfig.spacingM),
                        _buildTreasurerPicker(context),
                      ],
                      const SizedBox(height: ThemeConfig.spacingL),
                      SafaehSectionHeader(label: 'group_permissions'.tr()),
                      const SizedBox(height: ThemeConfig.spacingM),
                      _buildPermissionsPanel(context, dense: denseSettings),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Shared flat/emphasized tappable row (currency, settlement).
  Widget _buildSelectableFlatRow(
    BuildContext context, {
    required VoidCallback onTap,
    required Widget child,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: SafaehAccentSurfaces.emphasizedFill(
        colorScheme,
        subtle: context.safaehSubtleAccents,
      ),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: SafaehAccentSurfaces.emphasizedBorder(
                colorScheme,
                subtle: context.safaehSubtleAccents,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: child,
          ),
        ),
      ),
    );
  }

  void _openCurrencyPicker() {
    FocusManager.instance.primaryFocus?.unfocus();
    final stored = ref.read(favoriteCurrenciesProvider);
    final favorites = CurrencyHelpers.getEffectiveFavorites(stored);
    CurrencyHelpers.showPicker(
      context: context,
      favorite: favorites,
      onSelect: (Currency currency) {
        setState(() => _selectedCurrency = currency);
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // STEP 2 — Participants
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildStep2Participants(BuildContext context) {
    return WizardStepEnter(
      child: ListView(
        padding: const EdgeInsets.all(ThemeConfig.spacingM),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          const SizedBox(height: ThemeConfig.spacingM),
          _stepTitleBlock(
            titleKey: 'wizard_step2_title',
            subtitleKey: 'wizard_step2_subtitle',
          ),
          const SizedBox(height: ThemeConfig.spacingL),
          if (!widget.isPersonal) _buildDirectoryEditor(context),
        ],
      ),
    );
  }

  Widget _buildDirectoryEditor(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final profile = ref.watch(authUserProfileProvider).value;
    final profileName = profile?.name?.trim();
    final ownerName = (profileName != null && profileName.isNotEmpty)
        ? profileName
        : 'wizard_you'.tr();
    final owner = _DraftPerson(
      id: _draftOwnerId,
      name: ownerName,
      unnamedDependentCount: _ownerUnnamedDependentCount,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: SafaehAccentSurfaces.flatPanel(colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.account_tree_outlined, color: colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'participants'.tr(),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _householdCountingEnabled
                          ? 'household_enable_intro'.tr()
                          : 'household_counting_disabled_hint'.tr(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _householdCountingEnabled,
                onChanged: (value) =>
                    setState(() => _householdCountingEnabled = value),
              ),
            ],
          ),
          if (_householdCountingEnabled) ...[
            const SizedBox(height: 8),
            Text(
              'household_counting_example'.tr(),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          _buildDraftDirectoryRow(
            context,
            owner,
            depth: 0,
            avatarId: profile?.avatarId,
            isOwner: true,
          ),
          for (final person in _draftPeople.where(
            (person) => person.parentId == _draftOwnerId,
          ))
            ..._buildDraftDirectoryBranch(context, person, depth: 1),
          for (final person in _draftPeople.where(
            (person) => person.parentId == null,
          ))
            ..._buildDraftDirectoryBranch(context, person, depth: 0),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _participantController,
                  focusNode: _participantFocusNode,
                  decoration: InputDecoration(
                    hintText: 'wizard_participant_hint'.tr(),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.person_add_outlined),
                    counterText: '',
                  ),
                  maxLength: FormValidators.participantNameMax,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addParticipant(),
                ),
              ),
              const SizedBox(width: ThemeConfig.spacingS),
              FilledButton.tonal(
                focusNode: _addParticipantButtonFocusNode,
                onPressed: _addParticipant,
                child: Text('wizard_add'.tr()),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _householdCountingEnabled
                ? 'household_setup_later'.tr()
                : 'household_counting_disabled_hint'.tr(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (_householdCountingEnabled) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _householdPeopleLabel(_draftHouseholdPeopleCount),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildDraftDirectoryBranch(
    BuildContext context,
    _DraftPerson person, {
    required int depth,
  }) {
    final rows = <Widget>[
      _buildDraftDirectoryRow(context, person, depth: depth),
    ];
    for (final child in _draftChildren(person.id)) {
      rows.addAll(_buildDraftDirectoryBranch(context, child, depth: depth + 1));
    }
    return rows;
  }

  Widget _buildDraftDirectoryRow(
    BuildContext context,
    _DraftPerson person, {
    required int depth,
    String? avatarId,
    bool isOwner = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final children = _draftChildren(person.id);
    final directPeopleCount = 1 + person.unnamedDependentCount;
    final countLabel = _householdCountingEnabled && directPeopleCount > 1
        ? _householdDirectPeopleLabel(directPeopleCount)
        : (!_householdCountingEnabled && isOwner ? 'wizard_owner'.tr() : null);
    final subtitle = [
      ?countLabel,
      if (children.isNotEmpty) '${children.length} ${'named_dependents'.tr()}',
    ].join(' · ');
    return Padding(
      padding: EdgeInsetsDirectional.only(start: depth * 22.0, bottom: 6),
      child: Material(
        color: isOwner
            ? colorScheme.primaryContainer.withValues(alpha: 0.45)
            : colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isOwner
                ? colorScheme.primary.withValues(alpha: 0.35)
                : colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          contentPadding: const EdgeInsetsDirectional.only(start: 10, end: 4),
          leading: ParticipantAvatar(
            name: person.name,
            avatarId: avatarId,
            backgroundColor: isOwner
                ? colorScheme.primary.withValues(alpha: 0.16)
                : colorScheme.surfaceContainerHighest,
            foregroundColor: isOwner
                ? colorScheme.primary
                : colorScheme.onSurface,
          ),
          title: SafaehUserText(
            isOwner ? 'wizard_you'.tr() : person.name,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: subtitle.isEmpty ? null : Text(subtitle),
          trailing: (_householdCountingEnabled || !isOwner)
              ? PopupMenuButton<_DraftRowAction>(
                  onSelected: (action) {
                    switch (action) {
                      case _DraftRowAction.addChild:
                        _addDraftChild(person);
                      case _DraftRowAction.editCount:
                        _editDraftCount(personId: isOwner ? null : person.id);
                      case _DraftRowAction.remove:
                        if (!isOwner) _removeDraftPerson(person);
                    }
                  },
                  itemBuilder: (context) => [
                    if (_householdCountingEnabled)
                      PopupMenuItem(
                        value: _DraftRowAction.addChild,
                        child: Text('add_dependent'.tr()),
                      ),
                    if (_householdCountingEnabled)
                      PopupMenuItem(
                        value: _DraftRowAction.editCount,
                        child: Text('unnamed_dependents'.tr()),
                      ),
                    if (!isOwner)
                      PopupMenuItem(
                        value: _DraftRowAction.remove,
                        child: Text('remove'.tr()),
                      ),
                  ],
                )
              : null,
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // STEP 3 — Icon & Color
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildStep3IconColor(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final subtitleKey = widget.isPersonal
        ? 'wizard_step3_subtitle_personal'
        : 'wizard_step3_subtitle';
    final tileAnim = UiPerf.preferInstantShellTabs
        ? Duration.zero
        : ThemeConfig.animationShort;

    return WizardStepEnter(
      child: ListView(
        padding: const EdgeInsets.all(ThemeConfig.spacingM),
        children: [
          const SizedBox(height: ThemeConfig.spacingM),
          _stepTitleBlock(
            titleKey: 'wizard_step3_title',
            subtitleKey: subtitleKey,
          ),
          const SizedBox(height: ThemeConfig.spacingL),

          SafaehSectionHeader(label: 'wizard_icon_label'.tr()),
          const SizedBox(height: ThemeConfig.spacingM),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1,
            ),
            itemCount: groupIcons.length,
            itemBuilder: (context, index) {
              final opt = groupIcons[index];
              final isSelected = _selectedIcon == opt.key;
              return Material(
                color: isSelected
                    ? _selectedColor.withValues(alpha: 0.15)
                    : colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(ThemeConfig.radiusL),
                child: InkWell(
                  borderRadius: BorderRadius.circular(ThemeConfig.radiusL),
                  onTap: () => setState(() => _selectedIcon = opt.key),
                  child: AnimatedContainer(
                    duration: tileAnim,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(ThemeConfig.radiusL),
                      border: Border.all(
                        color: isSelected
                            ? _selectedColor
                            : colorScheme.outlineVariant.withValues(
                                alpha: 0.45,
                              ),
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          opt.icon,
                          size: 28,
                          color: isSelected
                              ? _selectedColor
                              : colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          opt.labelKey.tr(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isSelected
                                ? _selectedColor
                                : colorScheme.onSurfaceVariant,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: ThemeConfig.spacingXL),

          SafaehSectionHeader(label: 'wizard_color_label'.tr()),
          const SizedBox(height: ThemeConfig.spacingM),
          GroupColorPicker(
            selectedColor: _selectedColor,
            onColorSelected: (color) => setState(() => _selectedColor = color),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // STEP 4 — Summary
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildStep4Summary(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final iconDef = groupIcons.where((g) => g.key == _selectedIcon).firstOrNull;
    final totalParticipants = 1 + _draftPeople.length;

    return WizardStepEnter(
      child: ListView(
        padding: const EdgeInsets.all(ThemeConfig.spacingM),
        children: [
          const SizedBox(height: ThemeConfig.spacingM),
          _stepTitleBlock(
            titleKey: 'wizard_step4_title',
            subtitleKey: 'wizard_step4_subtitle',
          ),
          const SizedBox(height: ThemeConfig.spacingL),

          Container(
            key: const Key('wizard_review_card'),
            width: double.infinity,
            padding: const EdgeInsets.all(ThemeConfig.spacingL),
            decoration: SafaehAccentSurfaces.panel(
              colorScheme,
              subtle: context.safaehSubtleAccents,
              accentContainer: _selectedColor.withValues(alpha: 0.35),
              accentBorder: _selectedColor,
              radius: ThemeConfig.radiusXL,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Builder(
                    builder: (_) {
                      final fgOnColor = ThemeConfig.foregroundOnBackground(
                        _selectedColor,
                      );
                      return SafaehGlyphAvatar(
                        radius: 40,
                        backgroundColor: _selectedColor,
                        foregroundColor: fgOnColor,
                        icon:
                            iconDef != null && iconDef.key != groupIconLetterKey
                            ? iconDef.icon
                            : null,
                        letter: _nameController.text.trim(),
                      );
                    },
                  ),
                ),
                const SizedBox(height: ThemeConfig.spacingM),
                SafaehUserText(
                  _nameController.text.trim(),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: ThemeConfig.spacingL),
                const Divider(),
                const SizedBox(height: ThemeConfig.spacingXS),
                ..._reviewSummaryRows(
                  iconDef: iconDef,
                  totalParticipants: totalParticipants,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _reviewSummaryRows({
    required GroupIconOption? iconDef,
    required int totalParticipants,
  }) {
    final participantPeople = _flattenDraftPeople();
    final rows = <Widget>[
      _SummaryRow(
        icon: Icons.attach_money,
        label: 'currency'.tr(),
        value: CurrencyHelpers.shortLabel(_selectedCurrency),
        onEdit: () => _goToPage(0),
      ),
      if (widget.isPersonal)
        Builder(
          builder: (_) {
            final budgetCents = _budgetAmountCentsFromField();
            return _SummaryRow(
              icon: Icons.account_balance_wallet_outlined,
              label: 'my_budget'.tr(),
              value: budgetCents != null
                  ? CurrencyFormatter.formatCentsAsWholeUnits(
                      budgetCents,
                      _selectedCurrency.code,
                    )
                  : '—',
              onEdit: () => _goToPage(0),
            );
          },
        ),
      _SummaryRow(
        icon: Icons.people_outline,
        label: 'participants'.tr(),
        value: widget.isPersonal ? '1' : '$totalParticipants',
        onEdit: () => _goToPage(widget.isPersonal ? 0 : 1),
        below: !widget.isPersonal && participantPeople.isNotEmpty
            ? Wrap(
                spacing: ThemeConfig.spacingS,
                runSpacing: ThemeConfig.spacingS,
                alignment: WrapAlignment.start,
                crossAxisAlignment: WrapCrossAlignment.start,
                children: participantPeople
                    .map(
                      (person) => Chip(
                        label: SafaehUserText(person.name),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    )
                    .toList(),
              )
            : null,
      ),
      if (!widget.isPersonal && _householdCountingEnabled)
        _SummaryRow(
          icon: Icons.account_tree_outlined,
          label: 'household_counting'.tr(),
          value: _householdPeopleLabel(_draftHouseholdPeopleCount),
          onEdit: () => _goToPage(1),
        ),
      if (_selectedIcon != null)
        _SummaryRow(
          icon: iconDef?.icon ?? Icons.grid_view_rounded,
          label: 'wizard_icon_label'.tr(),
          value: iconDef?.labelKey.tr() ?? '',
          onEdit: () => _goToPage(widget.isPersonal ? 1 : 2),
        ),
      _SummaryRow(
        icon: Icons.palette_outlined,
        label: 'wizard_color_label'.tr(),
        onEdit: () => _goToPage(widget.isPersonal ? 1 : 2),
        valueChild: _ReviewColorSwatch(color: _selectedColor),
      ),
      if (!widget.isPersonal) ...[
        _SummaryRow(
          icon: Icons.account_balance_outlined,
          label: 'settlement_method'.tr(),
          value: settlementMethodLabel(_settlementMethod),
          onEdit: () => _goToPage(0),
        ),
        if (_settlementMethod == SettlementMethod.treasurer)
          _SummaryRow(
            icon: Icons.person_pin_circle_outlined,
            label: 'select_treasurer'.tr(),
            value: _treasurerDisplayName(),
            onEdit: () => _goToPage(0),
          ),
      ],
    ];
    return rows;
  }

  Widget _buildPermissionsPanel(BuildContext context, {required bool dense}) {
    return _formPanel(
      child: Column(
        children: [
          _permissionSwitch(
            titleKey: 'allow_add_expense',
            value: _allowMemberAddExpense,
            dense: dense,
            onChanged: (v) => setState(() => _allowMemberAddExpense = v),
          ),
          _permissionSwitch(
            titleKey: 'allow_change_settings',
            value: _allowMemberChangeSettings,
            dense: dense,
            onChanged: (v) => setState(() => _allowMemberChangeSettings = v),
          ),
          _permissionSwitch(
            titleKey: 'allow_expense_as_other',
            value: _allowExpenseAsOtherParticipant,
            dense: dense,
            onChanged: (v) =>
                setState(() => _allowExpenseAsOtherParticipant = v),
          ),
          _permissionSwitch(
            titleKey: 'allow_settle_for_others',
            value: _allowMemberSettleForOthers,
            dense: dense,
            onChanged: (v) => setState(() => _allowMemberSettleForOthers = v),
          ),
        ],
      ),
    );
  }

  Widget _permissionSwitch({
    required String titleKey,
    required bool value,
    required bool dense,
    required ValueChanged<bool> onChanged,
  }) {
    // ListTile paints its tile color and ink on the nearest Material. The
    // permissions panel itself is a decorated surface, so give each row its
    // own transparent Material layer to keep ripples visible without
    // changing the panel background.
    return Material(
      color: Colors.transparent,
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: dense,
        visualDensity: dense ? VisualDensity.compact : VisualDensity.standard,
        title: Text(
          titleKey.tr(),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  /// Owner display name for the treasurer picker (create-time, before save).
  String _ownerTreasurerLabel() {
    final user = ref.read(authServiceProvider).currentUser;
    final raw =
        user?.metadata['display_name'] as String? ??
        user?.fullName ??
        user?.email;
    final trimmed = raw?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return 'default_owner_name'.tr();
  }

  String _treasurerDisplayName() {
    final selected = _treasurerParticipantName?.trim();
    final participantNames = _flattenDraftPeople()
        .map((person) => person.name)
        .toSet();
    if (selected != null &&
        selected.isNotEmpty &&
        participantNames.contains(selected)) {
      return selected;
    }
    return _ownerTreasurerLabel();
  }

  void _syncTreasurerSelection() {
    final selected = _treasurerParticipantName?.trim();
    final participantNames = _flattenDraftPeople()
        .map((person) => person.name)
        .toSet();
    if (selected != null &&
        selected.isNotEmpty &&
        !participantNames.contains(selected)) {
      _treasurerParticipantName = null;
    }
  }

  Widget _buildTreasurerPicker(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    _syncTreasurerSelection();
    final valueLabel = _treasurerDisplayName();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'select_treasurer'.tr(),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: ThemeConfig.spacingS),
        Semantics(
          button: true,
          label: '${'select_treasurer'.tr()}: $valueLabel',
          child: _buildSelectableFlatRow(
            context,
            onTap: _showTreasurerPicker,
            child: Row(
              children: [
                Expanded(
                  child: Text(valueLabel, style: theme.textTheme.titleMedium),
                ),
                Icon(
                  Icons.arrow_drop_down,
                  color: colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showTreasurerPicker() async {
    FocusManager.instance.primaryFocus?.unfocus();
    _syncTreasurerSelection();
    final ownerLabel = _ownerTreasurerLabel();
    final chosen = await showOptionPickerSheet<String>(
      context,
      title: 'select_treasurer'.tr(),
      centerInFullViewport: true,
      selected: _treasurerParticipantName ?? '',
      options: [
        SheetPickerOption(value: '', label: ownerLabel),
        for (final person in _flattenDraftPeople())
          SheetPickerOption(value: person.name, label: person.name),
      ],
    );
    if (!mounted || chosen == null) return;
    setState(() => _treasurerParticipantName = chosen.isEmpty ? null : chosen);
  }

  void _goToPage(int page) {
    _animateToPage(page);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Summary row widget
// ─────────────────────────────────────────────────────────────────────────────

class _ReviewColorSwatch extends StatelessWidget {
  const _ReviewColorSwatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.onSurface;
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: outline.withValues(alpha: 0.28)),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final Widget? valueChild;
  final Widget? below;
  final VoidCallback onEdit;

  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.onEdit,
    this.value,
    this.valueChild,
    this.below,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final semanticValue = value?.trim();

    return Semantics(
      button: true,
      label: semanticValue != null && semanticValue.isNotEmpty
          ? '$label: $semanticValue'
          : label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onEdit,
          borderRadius: BorderRadius.circular(ThemeConfig.radiusM),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: ThemeConfig.spacingS),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(icon, size: 20, color: colorScheme.onSurfaceVariant),
                    const SizedBox(width: ThemeConfig.spacingM),
                    Expanded(
                      flex: 3,
                      child: Text(label, style: theme.textTheme.bodyMedium),
                    ),
                    const SizedBox(width: ThemeConfig.spacingM),
                    Expanded(
                      flex: 2,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child:
                            valueChild ??
                            Text(
                              value ?? '',
                              style: valueStyle,
                              textAlign: TextAlign.end,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                      ),
                    ),
                    const SizedBox(width: ThemeConfig.spacingS),
                    Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                if (below != null) ...[
                  const SizedBox(height: ThemeConfig.spacingS),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 20 + ThemeConfig.spacingM,
                    ),
                    child: below,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
