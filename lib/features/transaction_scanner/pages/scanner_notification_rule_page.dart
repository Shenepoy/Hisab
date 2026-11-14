import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/widgets/async_value_builder.dart';
import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/settings/providers/settings_framework_providers.dart';
import '../../../core/settings/settings_definitions.dart';
import '../../../core/widgets/toast.dart';
import '../domain/field_span.dart';
import '../domain/scanner_notification_log.dart';
import '../domain/scanner_pattern.dart';
import '../domain/transaction_intent.dart';
import '../providers/scanner_providers.dart';
import '../services/pattern_from_spans.dart';
import '../services/transaction_parser.dart';
import '../widgets/filter_rule_editor.dart';
import '../widgets/notification_annotator.dart';
import '../widgets/transaction_intent_icon.dart';

const _uuid = Uuid();

/// Teaches a parser rule from one history item and lets the user verify it
/// before saving. All edits stay local to the scanner database.
class ScannerNotificationRulePage extends ConsumerStatefulWidget {
  final ScannerNotificationLog log;

  /// Filter on the history list this rule was opened from, if any.
  final String? historyPackage;

  const ScannerNotificationRulePage({
    super.key,
    required this.log,
    this.historyPackage,
  });

  @override
  ConsumerState<ScannerNotificationRulePage> createState() =>
      _ScannerNotificationRulePageState();
}

class _ScannerNotificationRulePageState
    extends ConsumerState<ScannerNotificationRulePage> {
  late List<FieldSpan> _spans;
  late ScannerTransactionIntent _intent;
  late TextEditingController _testController;
  String _lastToken = '';

  ScannerNotificationLog get _log => widget.log;

  String get _historyParent =>
      RoutePaths.scannerHistoryParent(packageName: widget.historyPackage);

  ScannerTransactionIntent get _defaultIntent {
    final settings = ref.read(hisabSettingsProvidersProvider);
    return ScannerTransactionIntent.fromStorage(
      settings?.controller.get(scannerDefaultIntentSettingDef).toString(),
    );
  }

  @override
  void initState() {
    super.initState();
    final parsed = TransactionParser.parse(
      _log.rawText,
      notificationDate: _log.postedAt,
      senderPackage: _log.senderPackage,
      defaultIntent: _defaultIntent,
    );
    _spans = [...parsed.fieldSpans];
    _intent = parsed.intent == ScannerTransactionIntent.auto
        ? ScannerTransactionIntent.expense
        : parsed.intent;
    _testController = TextEditingController();
  }

  @override
  void dispose() {
    _testController.dispose();
    super.dispose();
  }

  ScannerPattern? _pattern({String id = 'preview'}) {
    return patternFromSpans(
      id: id,
      name: 'scanner_pattern_manual',
      senderMatch: _log.senderPackage,
      body: _log.rawText,
      spans: _spans,
      intent: _intent,
      createdAt: DateTime.now(),
    );
  }

  ParseResult? _parseWithPattern(String body) {
    final pattern = _pattern();
    if (pattern == null || body.trim().isEmpty) return null;
    return TransactionParser.parse(
      body,
      customPatterns: [pattern],
      notificationDate: _log.postedAt,
      senderPackage: _log.senderPackage,
      defaultIntent: _defaultIntent,
    );
  }

  void _applySpans(List<FieldSpan> spans) {
    setState(() => _spans = [...spans]);
  }

  Future<void> _savePattern() async {
    final pattern = _pattern(id: _uuid.v4());
    if (pattern == null) {
      if (mounted) {
        context.showError('scanner_manual_rule_requires_amount'.tr());
      }
      return;
    }
    await ref
        .read(scannerRepositoryProvider)
        .upsertPattern(pattern.copyWith(sampleText: _log.rawText));
    if (mounted) context.showSuccess('scanner_manual_rule_saved'.tr());
  }

  Future<void> _reviewTransaction() async {
    final draftId = _log.draftId;
    if (draftId == null) return;
    final draft = await ref
        .read(scannerRepositoryProvider)
        .getDraftById(draftId);
    if (!mounted || draft == null) return;
    await context.push(RoutePaths.scannerDraftDetail(draft.id));
  }

  Future<void> _showBlockDialog({String? initialWord}) async {
    final rule = await showFilterRuleEditor(
      context,
      fixedPackage: _log.senderPackage,
      initialWord: initialWord,
    );
    if (rule == null || !mounted) return;
    await saveFilterRule(ref, rule);
    if (mounted) context.showSuccess('scanner_block_saved'.tr());
  }

  Widget _resultSummary(BuildContext context, ParseResult? result) {
    final theme = Theme.of(context);
    if (result == null ||
        result.amountCents == null ||
        result.amountCents == 0) {
      return Text(
        'scanner_manual_rule_preview_empty'.tr(),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    final values = <String>[
      '${result.currencyCode ?? '—'} ${(result.amountCents!.abs() / 100).toStringAsFixed(2)}',
      if (result.convertedAmountCents != null &&
          result.convertedCurrencyCode != null)
        '→ ${result.convertedCurrencyCode} ${(result.convertedAmountCents!.abs() / 100).toStringAsFixed(2)}',
      if (result.conversionRate != null)
        '${'scanner_conversion_rate'.tr()}: ${result.conversionRate!.toStringAsFixed(4)}',
      if (result.feeAmountCents != null)
        '${'scanner_fee'.tr()}: ${result.feeCurrencyCode ?? result.convertedCurrencyCode ?? ''} ${(result.feeAmountCents!.abs() / 100).toStringAsFixed(2)}',
      if (result.transactionDate != null)
        result.transactionDate!.toString().substring(0, 16),
      result.intent.labelKey.tr(),
      if (result.merchantName != null) result.merchantName!,
      if (result.placeName != null) result.placeName!,
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: values
          .map((value) => Chip(label: SafaehUserText(value)))
          .toList(),
    );
  }

  Widget _previewCard(BuildContext context) {
    final theme = Theme.of(context);
    final pattern = _pattern();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'scanner_manual_rule_preview'.tr(),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (pattern == null)
              _resultSummary(context, null)
            else ...[
              _resultSummary(context, _parseWithPattern(_log.rawText)),
              const SizedBox(height: 10),
              Text(
                '${'scanner_pattern_amount'.tr()}: ${pattern.amountRegex}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
              if (pattern.currencyRegex != null)
                Text(
                  '${'scanner_pattern_currency'.tr()}: ${pattern.currencyRegex}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _historyPreview(
    BuildContext context,
    List<ScannerNotificationLog> logs,
  ) {
    final others = logs.where((log) => log.id != _log.id).toList();
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'scanner_manual_rule_preview_history'.tr(),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (others.isEmpty)
              Text(
                'scanner_manual_rule_no_history'.tr(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              ...others.take(8).map((log) {
                final result = _parseWithPattern(log.rawText);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SafaehUserText(
                        log.rawText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      _resultSummary(context, result),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _testCard(BuildContext context) {
    final testText = _testController.text.trim();
    final result = testText.isEmpty ? null : _parseWithPattern(testText);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'scanner_manual_rule_test_message'.tr(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _testController,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                hintText: 'scanner_test_paste_notification'.tr(),
              ),
            ),
            if (testText.isNotEmpty) ...[
              const SizedBox(height: 8),
              _resultSummary(context, result),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final hasSelectedToken = _lastToken.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _savePattern,
          icon: const Icon(Icons.save_outlined),
          label: Text('scanner_manual_rule_save'.tr()),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _showBlockDialog(),
          icon: const Icon(Icons.block),
          label: Text('scanner_block_sender'.tr()),
        ),
        OutlinedButton.icon(
          onPressed: hasSelectedToken
              ? () => _showBlockDialog(initialWord: _lastToken)
              : null,
          icon: const Icon(Icons.filter_alt_off_outlined),
          label: Text('scanner_block_word'.tr()),
        ),
        if (_log.draftId != null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _reviewTransaction,
            icon: const Icon(Icons.rate_review_outlined),
            label: Text('scanner_manual_rule_review'.tr()),
          ),
        ],
        if (_log.createdExpenseId != null && _log.targetGroupId != null)
          TextButton.icon(
            onPressed: () =>
                context.push(RoutePaths.groupDetail(_log.targetGroupId!)),
            icon: const Icon(Icons.groups_outlined),
            label: Text('scanner_manual_rule_open_group'.tr()),
          ),
        if (_log.outcome.isIgnored &&
            _log.amountCents != null &&
            _log.amountCents != 0)
          FilledButton.tonalIcon(
            onPressed: () async {
              await ref.read(scannerControllerProvider).promoteLogToDraft(_log);
              if (!context.mounted) return;
              context.showSuccess('scanner_catch_saved'.tr());
            },
            icon: const Icon(Icons.add_task),
            label: Text('scanner_action_catch'.tr()),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(
      scannerNotificationLogProvider(
        ScannerLogQuery(
          packageName: _log.senderPackage,
          filter: 'all',
          limit: scannerLogPageSize,
        ),
      ),
    );
    return NavBackScope(
      parentPath: _historyParent,
      currentPath: RoutePaths.scannerHistoryRule(
        _log.id,
        packageName: widget.historyPackage,
      ),
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: NavBackButton(parentPath: _historyParent),
            title: Text('scanner_manual_rule_title'.tr()),
          ),
          body: SafaehContentBand(
            railAware: true,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'scanner_manual_rule_body'.tr(),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                NotificationAnnotator(
                  title: _log.senderTitle ?? _log.senderPackage,
                  body: _log.rawText,
                  spans: _spans,
                  onSpansChanged: _applySpans,
                  selectedIntent: _intent,
                  onTokenTapped: (token) => setState(() => _lastToken = token),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ScannerTransactionIntent>(
                  initialValue: _intent,
                  decoration: InputDecoration(
                    labelText: 'scanner_transaction_intent'.tr(),
                    border: const OutlineInputBorder(),
                  ),
                  items: ScannerTransactionIntent.values
                      .where((value) => value != ScannerTransactionIntent.auto)
                      .map(
                        (value) => DropdownMenuItem(
                          value: value,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(transactionIntentIcon(value), size: 18),
                              const SizedBox(width: 10),
                              Flexible(child: Text(value.labelKey.tr())),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _intent = value);
                  },
                ),
                const SizedBox(height: 12),
                _previewCard(context),
                const SizedBox(height: 12),
                AsyncValueBuilder(
                  value: logsAsync,
                  data: (context, logs) => _historyPreview(context, logs),
                ),
                const SizedBox(height: 12),
                _testCard(context),
                const SizedBox(height: 12),
                _actions(context),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
