import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/utils/currency_helpers.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/toast.dart';
import '../../../core/settings/providers/settings_framework_providers.dart';
import '../../../core/settings/settings_definitions.dart';
import '../../groups/providers/groups_provider.dart';
import '../domain/draft_transaction.dart';
import '../domain/field_span.dart';
import '../domain/transaction_intent.dart';
import '../providers/scanner_providers.dart';
import '../services/pattern_from_spans.dart';
import '../services/transaction_parser.dart';
import '../widgets/draft_amount_section.dart';
import '../widgets/draft_destination_section.dart';
import '../widgets/draft_field_editors.dart';
import '../widgets/draft_review_summary.dart';
import '../widgets/notification_annotator.dart';
import '../widgets/transaction_intent_icon.dart';
import 'scanner_patterns_page.dart';

const _uuid = Uuid();

class DraftTransactionDetailPage extends ConsumerStatefulWidget {
  final DraftTransaction draft;

  /// Filter on the pending list this draft was opened from, if any.
  final String? listGroupId;

  const DraftTransactionDetailPage({
    super.key,
    required this.draft,
    this.listGroupId,
  });

  @override
  ConsumerState<DraftTransactionDetailPage> createState() =>
      _DraftTransactionDetailPageState();
}

class _DraftTransactionDetailPageState
    extends ConsumerState<DraftTransactionDetailPage> {
  late TextEditingController _merchantController;
  late TextEditingController _amountController;
  late TextEditingController _convertedAmountController;
  late TextEditingController _placeController;
  late List<FieldSpan> _spans;
  late String _currencyCode;
  late String? _convertedCurrencyCode;
  late ScannerTransactionIntent _intent;
  late String? _groupId;
  late String? _category;
  bool _spansEdited = false;

  DraftTransaction get _draft => widget.draft;

  String get _pendingParent =>
      RoutePaths.scannerPendingParent(groupId: widget.listGroupId);

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    _intent =
        draft.intent == ScannerTransactionIntent.auto ||
            (draft.intent == ScannerTransactionIntent.expense &&
                draft.amountCents < 0)
        ? (draft.amountCents < 0
              ? ScannerTransactionIntent.refund
              : ScannerTransactionIntent.expense)
        : draft.intent;
    _merchantController = TextEditingController(text: draft.merchantName ?? '');
    _placeController = TextEditingController(text: draft.placeName ?? '');
    _amountController = TextEditingController(
      text: (draft.amountCents.abs() / 100).toStringAsFixed(2),
    );
    _convertedAmountController = TextEditingController(
      text: draft.convertedAmountCents == null
          ? ''
          : (draft.convertedAmountCents!.abs() / 100).toStringAsFixed(2),
    );
    _currencyCode = draft.currencyCode;
    _convertedCurrencyCode = draft.convertedCurrencyCode;
    _spans = List.of(draft.fieldSpans);
    _groupId = draft.targetGroupId;
    _category = draft.merchantCategory;
    final settings = ref.read(hisabSettingsProvidersProvider);
    final fallback = settings?.controller.get(scannerDefaultGroupIdSettingDef);
    if (fallback is String && fallback.isNotEmpty) {
      _groupId ??= fallback;
    }
  }

  @override
  void dispose() {
    _merchantController.dispose();
    _amountController.dispose();
    _convertedAmountController.dispose();
    _placeController.dispose();
    super.dispose();
  }

  void _applySpans(List<FieldSpan> spans) {
    final values = valuesFromSpans(widget.draft.rawNotificationText, spans);
    setState(() {
      _spans = spans;
      _spansEdited = true;
      if (values.merchant != null) _merchantController.text = values.merchant!;
      if (values.place != null) _placeController.text = values.place!;
      if (values.amountCents != null) {
        _amountController.text = (values.amountCents! / 100).toStringAsFixed(2);
      }
      if (values.currency != null) _currencyCode = values.currency!;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final draft = widget.draft;
    final groups = ref.watch(groupsProvider).asData?.value ?? [];
    final settings = ref.watch(hisabSettingsProvidersProvider);
    final defaultIntent = ScannerTransactionIntent.fromStorage(
      settings?.controller.get(scannerDefaultIntentSettingDef).toString(),
    );
    final intentInference = TransactionParser.inferIntentDetails(
      draft.rawNotificationText,
      defaultIntent: defaultIntent,
    );
    // Pending drafts may have been created by an older parser version. Re-run
    // the current generic extractor for the review score so a persisted 70%
    // does not hide newly detected fields such as message dates or currencies.
    // Custom-pattern-only drafts keep their stored score when the generic
    // parser cannot recover an amount.
    final refreshedParse = TransactionParser.parse(
      draft.rawNotificationText,
      fallbackCurrency: draft.currencyCode,
      defaultIntent: defaultIntent,
    );
    final confidence = refreshedParse.amountCents == null
        ? draft.confidence
        : math.max(draft.confidence, refreshedParse.confidence).toDouble();
    final localDate = draft.transactionDate.toLocal();
    final formattedDate = MaterialLocalizations.of(context)
        .formatMediumDate(localDate);
    final formattedTime = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(localDate));

    return NavBackScope(
      parentPath: _pendingParent,
      currentPath: RoutePaths.scannerDraftDetail(
        draft.id,
        groupId: widget.listGroupId,
      ),
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: NavBackButton(parentPath: _pendingParent),
            title: Text('scanner_draft_detail'.tr()),
            actions: [
              IconButton(
                onPressed: () => _saveAsTemplate(context),
                icon: const Icon(Icons.school_outlined),
                tooltip: 'scanner_action_teach_template'.tr(),
              ),
              IconButton(
                onPressed: () {
                  ref.read(scannerControllerProvider).dismissDraft(draft.id);
                  popOrGo(context, _pendingParent);
                },
                icon: const Icon(Icons.delete_outline),
                tooltip: 'scanner_dismiss'.tr(),
              ),
            ],
          ),
          body: SafaehContentBand(
            railAware: true,
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                DraftReviewSummaryCard(
                  title: draft.displayTitle,
                  date: formattedDate,
                  time: formattedTime,
                  cardLastFour: draft.cardLastFour,
                  confidence: confidence,
                  intent: _intent,
                  intentInference: intentInference,
                ),
                const SizedBox(height: 12),
                NotificationAnnotator(
                  title: draft.senderTitle ?? draft.senderPackage,
                  body: draft.rawNotificationText,
                  spans: _spans,
                  onSpansChanged: _applySpans,
                  selectedIntent: _intent,
                  compact: true,
                ),
                const SizedBox(height: 12),
                DraftDetailSection(
                  icon: Icons.payments_outlined,
                  title: 'scanner_original_amount'.tr(),
                  child: DraftAmountSection(
                    amountController: _amountController,
                    currencyCode: _currencyCode,
                    onCurrencyTap: _openOriginalCurrencyPicker,
                    convertedAmountController: _convertedAmountController,
                    convertedCurrencyCode: _convertedCurrencyCode,
                    onConvertedCurrencyTap: _openConvertedCurrencyPicker,
                    onAmountChanged: (_) => setState(() {}),
                    onConvertedAmountChanged: (_) => setState(() {}),
                    convertedAmountCents: draft.convertedAmountCents,
                    conversionRate: _editedConversionRate(draft),
                    feeAmountCents: draft.feeAmountCents,
                    feeCurrencyCode: draft.feeCurrencyCode,
                  ),
                ),
                const SizedBox(height: 12),
                DraftDetailSection(
                  icon: Icons.edit_note_outlined,
                  title: 'scanner_detail_details'.tr(),
                  child: Column(
                    children: [
                      TextField(
                        controller: _merchantController,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: 'scanner_merchant'.tr(),
                          prefixIcon: const Icon(Icons.storefront_outlined),
                          filled: true,
                          fillColor: colorScheme.surface,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _placeController,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: 'scanner_place'.tr(),
                          prefixIcon: const Icon(Icons.location_on_outlined),
                          filled: true,
                          fillColor: colorScheme.surface,
                          isDense: true,
                        ),
                      ),
                      if (draft.locationAddress?.trim().isNotEmpty == true) ...[
                        const SizedBox(height: 10),
                        DraftReadOnlyDetail(
                          icon: Icons.location_on_outlined,
                          label: 'scanner_captured_address'.tr(),
                          value: draft.locationAddress!.trim(),
                        ),
                      ],
                      if (draft.cardLastFour?.isNotEmpty == true) ...[
                        const SizedBox(height: 10),
                        DraftReadOnlyDetail(
                          icon: Icons.credit_card_outlined,
                          label: 'scanner_card'.tr(),
                          value: '•••• ${draft.cardLastFour}',
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                DraftDetailSection(
                  icon: transactionIntentIcon(_intent),
                  title: 'scanner_detail_transaction'.tr(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DraftIntentDropdown(
                        value: _intent,
                        onChanged: (value) => setState(() => _intent = value),
                      ),
                      if (_intent.isPending) ...[
                        const SizedBox(height: 10),
                        const DraftPendingReviewNotice(),
                      ],
                      const SizedBox(height: 14),
                      Text(
                        'scanner_detail_optional_category'.tr(),
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      DraftCategoryDropdown(
                        value: _category,
                        onChanged: (value) => setState(() => _category = value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                DraftDestinationSection(
                  groups: groups,
                  selectedId: _groupId,
                  onSelected: (id) => setState(() => _groupId = id),
                ),
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton.icon(
                onPressed: _intent.isPending ? null : () => _confirm(context),
                icon: const Icon(Icons.check),
                label: Text('scanner_confirm_add_transaction'.tr()),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirm(BuildContext context) async {
    final editedMerchant = _merchantController.text.trim();
    final editedCents = _parseEditableCents(_amountController.text);
    if (editedCents == null) {
      context.showToast('scanner_invalid_amount'.tr());
      return;
    }

    int? editedConvertedCents;
    if (_convertedCurrencyCode != null &&
        _convertedAmountController.text.trim().isNotEmpty) {
      editedConvertedCents = _parseEditableCents(
        _convertedAmountController.text,
      );
      if (editedConvertedCents == null) {
        context.showToast('scanner_invalid_actual_amount'.tr());
        return;
      }
    }

    final ok = await ref
        .read(scannerControllerProvider)
        .confirmDraft(
          widget.draft.id,
          targetGroupId: _groupId,
          overrideMerchant: editedMerchant.isNotEmpty ? editedMerchant : null,
          overrideAmountCents: _intent.signedAmount(editedCents),
          overrideCurrencyCode: _currencyCode,
          overrideConvertedAmountCents: editedConvertedCents,
          overrideConvertedCurrencyCode: editedConvertedCents == null
              ? null
              : _convertedCurrencyCode,
          overrideIntent: _intent,
          overridePlace: _placeController.text.trim().isEmpty
              ? null
              : _placeController.text.trim(),
          overrideCategory: _category,
        );
    if (!context.mounted) return;
    if (!ok) {
      context.showToast('scanner_confirm_failed'.tr());
      return;
    }

    // The user corrected the highlighted fields before confirming: that is
    // exactly the signal a sender template should capture.
    if (_spansEdited && _draft.matchedPatternId == null) {
      final teach = await showConfirmSheet(
        context,
        title: 'scanner_teach_after_confirm_title'.tr(),
        content: 'scanner_teach_after_confirm_body'.tr(),
        confirmLabel: 'scanner_action_teach_template'.tr(),
        centerInFullViewport: false,
      );
      if (teach == true && context.mounted) {
        await _saveAsTemplate(context, silent: true);
      }
    }
    if (context.mounted) popOrGo(context, _pendingParent);
  }

  Future<void> _saveAsTemplate(
    BuildContext context, {
    bool silent = false,
  }) async {
    final pattern = patternFromSpans(
      id: _uuid.v4(),
      name: 'scanner_pattern_manual',
      senderMatch: _draft.senderPackage,
      body: _draft.rawNotificationText,
      spans: _spans,
      intent: _intent,
      createdAt: DateTime.now(),
    );
    if (pattern == null) {
      if (!silent) {
        context.showError('scanner_manual_rule_requires_amount'.tr());
      }
      return;
    }
    await ref
        .read(scannerRepositoryProvider)
        .upsertPattern(
          pattern.copyWith(sampleText: _draft.rawNotificationText),
        );
    if (!silent && context.mounted) {
      context.showSuccess('scanner_manual_rule_saved'.tr());
    }
  }

  int? _parseEditableCents(String raw) {
    final value = double.tryParse(raw.trim().replaceAll(',', ''));
    if (value == null || value <= 0) return null;
    return (value * 100).round();
  }

  double? _editedConversionRate(DraftTransaction draft) {
    final original = double.tryParse(_amountController.text.trim());
    final converted = double.tryParse(_convertedAmountController.text.trim());
    if (original != null &&
        original > 0 &&
        converted != null &&
        converted > 0) {
      return original / converted;
    }
    return draft.conversionRate;
  }

  void _openOriginalCurrencyPicker() {
    _showCurrencyPicker(
      onSelected: (code) => setState(() => _currencyCode = code),
    );
  }

  void _openConvertedCurrencyPicker() {
    _showCurrencyPicker(
      onSelected: (code) => setState(() => _convertedCurrencyCode = code),
    );
  }

  void _showCurrencyPicker({required ValueChanged<String> onSelected}) {
    FocusManager.instance.primaryFocus?.unfocus();
    final favorites = CurrencyHelpers.getEffectiveFavorites(
      ref.read(favoriteCurrenciesProvider),
    );
    CurrencyHelpers.showPicker(
      context: context,
      favorite: favorites,
      onSelect: (currency) => onSelected(currency.code),
    );
  }
}
