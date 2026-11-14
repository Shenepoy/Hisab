import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../../core/widgets/toast.dart';
import '../domain/scanner_pattern.dart';
import '../domain/transaction_intent.dart';
import '../providers/scanner_providers.dart';
import '../utils/scanner_pattern_labels.dart';
import '../widgets/scanner_empty_state.dart';
import '../widgets/scanner_rule_list_scaffold.dart';
import '../widgets/transaction_intent_icon.dart';

const _uuid = Uuid();

/// Global view of every template across senders.
class ScannerPatternsPage extends ConsumerWidget {
  const ScannerPatternsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ScannerRuleListScaffold<ScannerPattern>(
      title: 'scanner_patterns_title'.tr(),
      parentPath: RoutePaths.scanner,
      currentPath: RoutePaths.scannerPatterns,
      items: ref.watch(scannerPatternsProvider),
      emptyState: ScannerEmptyState(
        icon: Icons.pattern,
        title: 'scanner_no_patterns'.tr(),
        subtitle: 'scanner_patterns_advanced_hint'.tr(),
      ),
      onAdd: () => context.push(RoutePaths.scannerPatternEditor()),
      itemBuilder: (context, pattern) =>
          ScannerPatternTile(pattern: pattern, showSender: true),
    );
  }
}

/// One template row. Used by the global list and the sender detail page.
class ScannerPatternTile extends ConsumerWidget {
  final ScannerPattern pattern;
  final bool showSender;

  const ScannerPatternTile({
    super.key,
    required this.pattern,
    this.showSender = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final parts = <String>[
      pattern.intent.labelKey.tr(),
      if (showSender)
        pattern.isGlobal ? 'scanner_pattern_global'.tr() : pattern.senderMatch,
      '${pattern.successCount} ${'scanner_matches'.tr()}',
    ];
    return ListTile(
      leading: SafaehGlyphAvatar(
        icon: pattern.isGlobal ? Icons.public : Icons.edit_note,
        backgroundColor: pattern.isGlobal
            ? theme.colorScheme.tertiaryContainer
            : theme.colorScheme.primaryContainer,
        foregroundColor: pattern.isGlobal
            ? theme.colorScheme.onTertiaryContainer
            : theme.colorScheme.onPrimaryContainer,
      ),
      title: SafaehUserText(scannerPatternDisplayName(pattern.name)),
      subtitle: Text(
        parts.join('  •  '),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Switch.adaptive(
        value: pattern.enabled,
        onChanged: (v) => unawaited(_save(ref, pattern.copyWith(enabled: v))),
      ),
      onTap: () =>
          context.push(RoutePaths.scannerPatternEditor(patternId: pattern.id)),
      onLongPress: () => _showActions(context, ref),
    );
  }

  Future<void> _showActions(BuildContext context, WidgetRef ref) async {
    final action = await showActionSheet<String>(
      context,
      title: scannerPatternDisplayName(pattern.name),
      centerInFullViewport: false,
      actions: [
        if (showSender && !pattern.isGlobal)
          SheetAction(
            value: 'sender',
            label: 'scanner_open_sender'.tr(),
            leading: const Icon(Icons.app_shortcut),
          ),
        SheetAction(
          value: 'delete',
          label: 'delete'.tr(),
          leading: const Icon(Icons.delete_outline),
          destructive: true,
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case 'sender':
        unawaited(
          context.push(RoutePaths.scannerSenderDetail(pattern.senderMatch)),
        );
      case 'delete':
        final confirmed = await showConfirmSheet(
          context,
          title: 'scanner_delete_pattern'.tr(),
          content: scannerPatternDisplayName(pattern.name),
          confirmLabel: 'delete'.tr(),
          isDestructive: true,
          centerInFullViewport: false,
        );
        if (confirmed != true) return;
        await ref.read(scannerRepositoryProvider).deletePattern(pattern.id);
      default:
        return;
    }
  }

  Future<void> _save(WidgetRef ref, ScannerPattern updated) async {
    await ref.read(scannerRepositoryProvider).upsertPattern(updated);
  }
}

/// Editor page for creating or modifying a scanner template.
class ScannerPatternEditorPage extends ConsumerStatefulWidget {
  final ScannerPattern? existing;
  final String? initialSenderMatch;
  final String? initialSampleText;

  const ScannerPatternEditorPage({
    super.key,
    this.existing,
    this.initialSenderMatch,
    this.initialSampleText,
  });

  @override
  ConsumerState<ScannerPatternEditorPage> createState() =>
      _ScannerPatternEditorPageState();
}

class _ScannerPatternEditorPageState
    extends ConsumerState<ScannerPatternEditorPage> {
  late TextEditingController _nameCtrl;
  late TextEditingController _senderCtrl;
  late TextEditingController _amountCtrl;
  late TextEditingController _currencyCtrl;
  late TextEditingController _cardCtrl;
  late TextEditingController _merchantCtrl;
  late TextEditingController _dateCtrl;
  late TextEditingController _dateFormatCtrl;
  late TextEditingController _testCtrl;
  late ScannerTransactionIntent _intent;
  String? _testResult;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _senderCtrl = TextEditingController(
      text: e?.senderMatch ?? widget.initialSenderMatch ?? '*',
    );
    _amountCtrl = TextEditingController(text: e?.amountRegex ?? '');
    _currencyCtrl = TextEditingController(text: e?.currencyRegex ?? '');
    _cardCtrl = TextEditingController(text: e?.cardRegex ?? '');
    _merchantCtrl = TextEditingController(text: e?.merchantRegex ?? '');
    _dateCtrl = TextEditingController(text: e?.dateRegex ?? '');
    _dateFormatCtrl = TextEditingController(text: e?.dateFormat ?? '');
    _testCtrl = TextEditingController(
      text: e?.sampleText ?? widget.initialSampleText ?? '',
    );
    _intent = e?.intent ?? ScannerTransactionIntent.auto;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _senderCtrl.dispose();
    _amountCtrl.dispose();
    _currencyCtrl.dispose();
    _cardCtrl.dispose();
    _merchantCtrl.dispose();
    _dateCtrl.dispose();
    _dateFormatCtrl.dispose();
    _testCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    return NavBackScope(
      parentPath: RoutePaths.scannerPatterns,
      currentPath: RoutePaths.scannerPatternEditor(
        patternId: widget.existing?.id,
      ),
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: const NavBackButton(
              parentPath: RoutePaths.scannerPatterns,
            ),
            title: Text(
              isNew ? 'scanner_new_pattern'.tr() : 'scanner_edit_pattern'.tr(),
            ),
          ),
          body: SafaehContentBand(
            railAware: true,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _field(_nameCtrl, 'scanner_pattern_name'.tr()),
                _field(
                  _senderCtrl,
                  'scanner_pattern_sender'.tr(),
                  hint: 'scanner_pattern_sender_hint'.tr(),
                  helper: 'scanner_pattern_sender_helper'.tr(),
                ),
                _field(
                  _amountCtrl,
                  'scanner_pattern_amount'.tr(),
                  hint: 'scanner_pattern_amount_hint'.tr(),
                  required: true,
                ),
                _field(
                  _currencyCtrl,
                  'scanner_pattern_currency'.tr(),
                  hint: 'scanner_pattern_currency_hint'.tr(),
                ),
                _field(
                  _cardCtrl,
                  'scanner_pattern_card'.tr(),
                  hint: 'scanner_pattern_card_hint'.tr(),
                ),
                _field(
                  _merchantCtrl,
                  'scanner_pattern_merchant'.tr(),
                  hint: 'scanner_pattern_merchant_hint'.tr(),
                ),
                _field(
                  _dateCtrl,
                  'scanner_pattern_date'.tr(),
                  hint: 'scanner_pattern_date_hint'.tr(),
                ),
                _field(
                  _dateFormatCtrl,
                  'scanner_pattern_date_format'.tr(),
                  hint: 'scanner_pattern_date_format_hint'.tr(),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<ScannerTransactionIntent>(
                  initialValue: _intent,
                  decoration: InputDecoration(
                    labelText: 'scanner_transaction_intent'.tr(),
                    border: const OutlineInputBorder(),
                  ),
                  items: ScannerTransactionIntent.values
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

                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 8),

                Text(
                  'scanner_test_pattern'.tr(),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _testCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'scanner_test_paste_notification'.tr(),
                    helperText: 'scanner_pattern_sample_helper'.tr(),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _runTest,
                  icon: const Icon(Icons.play_arrow),
                  label: Text('scanner_test_run'.tr()),
                ),
                if (_testResult != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _testResult!,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontFamily: 'monospace'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: Text('scanner_save_pattern'.tr()),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String label, {
    String? hint,
    String? helper,
    bool required = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: ctrl,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          hintText: hint,
          helperText: helper,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }

  void _runTest() {
    final text = _testCtrl.text.trim();
    if (text.isEmpty || _amountCtrl.text.trim().isEmpty) {
      setState(() => _testResult = 'scanner_test_need_text_and_amount'.tr());
      return;
    }

    try {
      final pattern = _buildPattern();
      final result = _tryMatch(text, pattern);
      setState(() => _testResult = result);
    } catch (e) {
      setState(
        () => _testResult = 'scanner_test_regex_error'.tr(
          namedArgs: {'details': '$e'},
        ),
      );
    }
  }

  String _tryMatch(String text, ScannerPattern pattern) {
    final notFound = 'scanner_test_not_found'.tr();
    final buf = StringBuffer();
    final amountMatch = RegExp(pattern.amountRegex).firstMatch(text);
    buf.writeln(
      'scanner_test_amount'.tr(
        namedArgs: {
          'value': amountMatch?.group(1) ?? amountMatch?.group(0) ?? notFound,
        },
      ),
    );

    void optional(String? regex, String key, {int group = 1}) {
      if (regex == null || regex.isEmpty) return;
      final m = RegExp(regex).firstMatch(text);
      buf.writeln(key.tr(namedArgs: {'value': m?.group(group) ?? notFound}));
    }

    optional(pattern.currencyRegex, 'scanner_test_currency');
    optional(pattern.cardRegex, 'scanner_test_card');
    optional(pattern.merchantRegex, 'scanner_test_merchant');
    optional(pattern.dateRegex, 'scanner_test_date', group: 0);
    return buf.toString().trim();
  }

  String? _clean(TextEditingController ctrl) {
    final value = ctrl.text.trim();
    return value.isEmpty ? null : value;
  }

  ScannerPattern _buildPattern() {
    final sender = _senderCtrl.text.trim();
    return ScannerPattern(
      id: widget.existing?.id ?? _uuid.v4(),
      name: _nameCtrl.text.trim(),
      senderMatch: sender.isEmpty ? '*' : sender,
      amountRegex: _amountCtrl.text.trim(),
      currencyRegex: _clean(_currencyCtrl),
      cardRegex: _clean(_cardCtrl),
      merchantRegex: _clean(_merchantCtrl),
      dateRegex: _clean(_dateCtrl),
      dateFormat: _clean(_dateFormatCtrl),
      sampleText: _clean(_testCtrl),
      intent: _intent,
      enabled: widget.existing?.enabled ?? true,
      successCount: widget.existing?.successCount ?? 0,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty || _amountCtrl.text.trim().isEmpty) {
      context.showError('scanner_pattern_required_fields'.tr());
      return;
    }
    try {
      RegExp(_amountCtrl.text.trim());
    } on FormatException {
      context.showError('scanner_filter_invalid_regex'.tr());
      return;
    }

    final pattern = _buildPattern();
    await ref.read(scannerRepositoryProvider).upsertPattern(pattern);
    if (!mounted) return;
    popOrGo(context, RoutePaths.scannerPatterns);
  }
}
