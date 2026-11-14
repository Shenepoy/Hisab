import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back.dart';
import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/widgets/async_value_builder.dart';
import '../../../core/widgets/error_content.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../../groups/providers/groups_provider.dart';
import '../domain/scanner_filter_rule.dart';
import '../domain/sender_rule.dart';
import '../domain/transaction_intent.dart';
import '../providers/scanner_providers.dart';
import '../services/sender_word_filters.dart';
import '../utils/default_scanner_filters.dart';
import '../utils/suggested_apps.dart';
import '../widgets/filter_rule_editor.dart';
import '../widgets/scanner_group_picker.dart';
import '../widgets/scanner_log_tile.dart';
import '../widgets/scanner_word_chips.dart';
import '../widgets/transaction_intent_icon.dart';
import 'scanner_block_rules_page.dart';
import 'scanner_patterns_page.dart';
import 'sender_rules_page.dart';

/// Everything about one sender in one place: destination, default intent,
/// filter mode, block/allow words, templates, and recent notifications with
/// teach/block quick actions.
class SenderDetailPage extends ConsumerWidget {
  const SenderDetailPage({super.key, required this.packageName});

  final String packageName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ruleAsync = ref.watch(senderRuleProvider(packageName));
    final parentPath = RoutePaths.scannerSenders;
    final currentPath = RoutePaths.scannerSenderDetail(packageName);
    return NavBackScope(
      parentPath: parentPath,
      currentPath: currentPath,
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) {
          return AsyncValueBuilder<SenderRule?>(
            value: ruleAsync,
            loading: (context) => Scaffold(
              appBar: SafaehContentAlignedAppBar.forContentArea(
                context,
                contentAreaWidth: contentAreaWidth,
                leading: NavBackButton(parentPath: parentPath),
                title: Text(packageName),
              ),
              body: LoadingContent,
            ),
            empty: (context) => Scaffold(
              appBar: SafaehContentAlignedAppBar.forContentArea(
                context,
                contentAreaWidth: contentAreaWidth,
                leading: NavBackButton(parentPath: parentPath),
                title: Text(packageName),
              ),
              body: Center(child: Text('scanner_item_not_found'.tr())),
            ),
            error: (context, e, st) => Scaffold(
              appBar: SafaehContentAlignedAppBar.forContentArea(
                context,
                contentAreaWidth: contentAreaWidth,
                leading: NavBackButton(parentPath: parentPath),
                title: const SizedBox.shrink(),
              ),
              body: ErrorContentWidget(
                message: e.toString(),
                details: e.toString(),
                stackTrace: st,
              ),
            ),
            data: (context, rule) => _SenderDetailBody(rule: rule!),
          );
        },
      ),
    );
  }
}

class _SenderDetailBody extends ConsumerWidget {
  const _SenderDetailBody({required this.rule});

  final SenderRule rule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final filters = ref.watch(senderFilterRulesProvider(rule.packageName));
    final patterns = ref.watch(senderPatternsProvider(rule.packageName));
    final recent = ref.watch(
      scannerNotificationLogProvider(
        ScannerLogQuery(
          packageName: rule.packageName,
          filter: 'all',
          limit: 10,
        ),
      ),
    );
    final groups = ref.watch(groupsProvider).asData?.value ?? const [];

    final parentPath = RoutePaths.scannerSenders;
    return SafaehContentAlignedPage(
      builder: (context, contentAreaWidth) => Scaffold(
        appBar: SafaehContentAlignedAppBar.forContentArea(
          context,
          contentAreaWidth: contentAreaWidth,
          leading: NavBackButton(parentPath: parentPath),
          title: SafaehUserText(rule.displayName),
          actions: [
            IconButton(
              tooltip: 'scanner_history_title'.tr(),
              icon: const Icon(Icons.history),
              onPressed: () => context.push(
                RoutePaths.scannerHistoryForPackage(rule.packageName),
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                switch (value) {
                  case 'rename':
                    await _rename(context, ref);
                  case 'delete':
                    final deleted = await confirmDeleteSender(
                      context,
                      ref,
                      rule,
                    );
                    if (deleted && context.mounted) {
                      popOrGo(context, parentPath);
                    }
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'rename',
                  child: Text('scanner_sender_rename'.tr()),
                ),
                PopupMenuItem(value: 'delete', child: Text('delete'.tr())),
              ],
            ),
          ],
        ),
        body: SafaehContentBand(
          railAware: true,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      title: Text('scanner_sender_enabled'.tr()),
                      subtitle: Text(
                        '${rule.packageName}  •  ${rule.matchCount} ${'scanner_matches'.tr()}',
                        style: theme.textTheme.bodySmall,
                      ),
                      value: rule.enabled,
                      onChanged: (v) =>
                          saveSenderRule(ref, rule.copyWith(enabled: v)),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.group_outlined),
                      title: Text('scanner_sender_destination'.tr()),
                      subtitle: groups.isEmpty
                          ? Text('scanner_no_groups'.tr())
                          : ScannerGroupPicker(
                              groups: groups,
                              selectedId: rule.targetGroupId,
                              compact: true,
                              onSelected: (id) => saveSenderRule(
                                ref,
                                rule.copyWith(targetGroupId: id),
                              ),
                            ),
                      trailing: rule.targetGroupId == null
                          ? null
                          : IconButton(
                              tooltip: 'scanner_sender_use_default'.tr(),
                              icon: const Icon(Icons.clear),
                              onPressed: () => saveSenderRule(
                                ref,
                                rule.copyWith(clearTargetGroupId: true),
                              ),
                            ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.swap_vert),
                      title: Text('scanner_sender_default_intent'.tr()),
                      subtitle:
                          DropdownButtonFormField<ScannerTransactionIntent>(
                            initialValue:
                                rule.defaultIntent ??
                                ScannerTransactionIntent.auto,
                            isExpanded: true,
                            decoration: const InputDecoration(isDense: true),
                            items: ScannerTransactionIntent.values
                                .where((v) => !v.isPending)
                                .map(
                                  (value) => DropdownMenuItem(
                                    value: value,
                                    child: Row(
                                      children: [
                                        Icon(
                                          transactionIntentIcon(value),
                                          size: 18,
                                        ),
                                        const SizedBox(width: 10),
                                        Flexible(
                                          child: Text(
                                            value ==
                                                    ScannerTransactionIntent
                                                        .auto
                                                ? 'scanner_sender_intent_app_default'
                                                      .tr()
                                                : value.labelKey.tr(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              if (value == null) return;
                              saveSenderRule(
                                ref,
                                value == ScannerTransactionIntent.auto
                                    ? rule.copyWith(clearDefaultIntent: true)
                                    : rule.copyWith(defaultIntent: value),
                              );
                            },
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              SafaehSectionHeader(
                label: 'scanner_sender_filters_title'.tr(),
                subtitle: isMessagingScannerPackage(rule.packageName)
                    ? 'scanner_sender_filters_subtitle_sms'.tr()
                    : 'scanner_sender_filters_subtitle'.tr(),
                trailing: IconButton.filledTonal(
                  onPressed: () => _addFilter(context, ref),
                  icon: const Icon(Icons.add),
                  tooltip: 'scanner_add'.tr(),
                ),
              ),
              if (!isMessagingScannerPackage(rule.packageName)) ...[
                SegmentedButton<SenderFilterMode>(
                  segments: [
                    ButtonSegment(
                      value: SenderFilterMode.all,
                      label: Text('scanner_filter_mode_all'.tr()),
                    ),
                    ButtonSegment(
                      value: SenderFilterMode.allowWords,
                      label: Text('scanner_filter_mode_allow_words'.tr()),
                    ),
                  ],
                  selected: {
                    rule.filterMode == SenderFilterMode.allowWords
                        ? SenderFilterMode.allowWords
                        : SenderFilterMode.all,
                  },
                  onSelectionChanged: (values) => saveSenderRule(
                    ref,
                    rule.copyWith(filterMode: values.first),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              AsyncValueBuilder(
                value: filters,
                loading: (_) => const LinearProgressIndicator(),
                data: (context, rules) {
                  final words = wordFiltersFromRules(rules);
                  final advanced = rules
                      .where((r) => r.isRegex || r.appliesToWholeSender)
                      .toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isMessagingScannerPackage(rule.packageName)) ...[
                        Text(
                          'scanner_bank_names_title'.tr(),
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'scanner_bank_names_subtitle'.tr(),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ScannerWordChips(
                          selected: words.bankNames,
                          suggestions: suggestedBankNames,
                          onChanged: (names) => _saveWords(
                            ref,
                            bankNames: names,
                            blockWords: words.blockWords,
                          ),
                          addHint: 'scanner_bank_names_add_hint'.tr(),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        'scanner_ignore_words_title'.tr(),
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'scanner_ignore_words_subtitle'.tr(),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ScannerWordChips(
                        selected: words.blockWords,
                        suggestions: defaultScannerBlockWords,
                        onChanged: (block) => _saveWords(
                          ref,
                          bankNames: words.bankNames,
                          blockWords: block,
                        ),
                        addHint: 'scanner_ignore_words_add_hint'.tr(),
                      ),
                      if (advanced.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        for (final r in advanced)
                          ScannerFilterRuleTile(
                            rule: r,
                            onEdit: () => _addFilter(context, ref, r),
                          ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              SafaehSectionHeader(
                label: 'scanner_sender_templates_title'.tr(),
                subtitle: 'scanner_sender_templates_subtitle'.tr(),
                trailing: IconButton.filledTonal(
                  onPressed: () => context.push(
                    RoutePaths.scannerPatternEditor(
                      senderPackage: rule.packageName,
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  tooltip: 'scanner_add'.tr(),
                ),
              ),
              AsyncValueBuilder(
                value: patterns,
                loading: (_) => const LinearProgressIndicator(),
                data: (context, list) {
                  final own = list.where((p) => !p.isGlobal).toList();
                  final global = list.where((p) => p.isGlobal).toList();
                  if (own.isEmpty && global.isEmpty) {
                    return SafaehEmptyState(
                      icon: Icons.pattern,
                      title: 'scanner_sender_no_templates'.tr(),
                      iconSize: 36,
                    );
                  }
                  return Column(
                    children: [
                      for (final p in own) ScannerPatternTile(pattern: p),
                      if (global.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              'scanner_pattern_global'.tr(),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        for (final p in global) ScannerPatternTile(pattern: p),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              SafaehSectionHeader(
                label: 'scanner_sender_recent_title'.tr(),
                subtitle: 'scanner_sender_recent_subtitle'.tr(),
              ),
              AsyncValueBuilder(
                value: recent,
                loading: (_) => const LinearProgressIndicator(),
                data: (context, logs) => logs.isEmpty
                    ? SafaehEmptyState(
                        icon: Icons.history,
                        title: 'scanner_history_empty'.tr(),
                        iconSize: 36,
                      )
                    : Column(
                        children: [
                          for (final log in logs)
                            ScannerLogTile(log: log, showSender: false),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveWords(
    WidgetRef ref, {
    required Set<String> bankNames,
    required Set<String> blockWords,
  }) async {
    await replacePlainWordFilters(
      repo: ref.read(scannerRepositoryProvider),
      packageName: rule.packageName,
      allowWords: isMessagingScannerPackage(rule.packageName)
          ? bankNames
          : null,
      blockWords: blockWords,
      now: DateTime.now(),
    );
    refreshSenderRules(ref);
  }

  Future<void> _addFilter(
    BuildContext context,
    WidgetRef ref, [
    ScannerFilterRule? existing,
  ]) async {
    final result = await showFilterRuleEditor(
      context,
      existing: existing,
      fixedPackage: rule.packageName,
      initialKind: rule.filterMode == SenderFilterMode.allowWords
          ? ScannerFilterKind.allow
          : ScannerFilterKind.block,
    );
    if (result == null) return;
    await saveFilterRule(ref, result);
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final value = await showTextInputSheet(
      context,
      title: 'scanner_sender_rename'.tr(),
      initialValue: rule.senderLabel ?? '',
      hint: 'scanner_hint_sender_label'.tr(),
      centerInFullViewport: false,
    );
    if (value == null) return;
    await saveSenderRule(
      ref,
      rule.copyWith(senderLabel: value.trim().isEmpty ? null : value.trim()),
    );
  }
}
