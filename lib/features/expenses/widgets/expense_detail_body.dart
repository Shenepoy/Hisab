import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:safaeh/safaeh.dart';

import '../../../core/navigation/nav_back.dart';
import '../../../core/platform/ui_perf.dart';
import '../../../core/receipt/receipt_image_view.dart';
import '../../../core/services/household_service.dart';
import '../../../core/widgets/amount_with_secondary_display.dart';
import '../../../core/widgets/map/expense_location_picker_page.dart';
import '../../../core/widgets/map/expense_map_preview.dart';
import '../../../core/widgets/map/open_in_maps.dart';
import '../../../core/widgets/toast.dart';
import '../../../core/widgets/participant_avatar.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';

import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/expense_display_title.dart';
import '../../../core/widgets/missing_route_page.dart';
import '../../../domain/domain.dart';
import '../../groups/providers/groups_provider.dart';
import '../category_icons.dart';

/// Body content for a single expense in the detail shell (no Scaffold).
class ExpenseDetailBody extends ConsumerWidget {
  final String groupId;
  final String expenseId;

  const ExpenseDetailBody({
    super.key,
    required this.groupId,
    required this.expenseId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Prefer the group list stream so PageView neighbors share one DB watch
    // instead of N× watchById polls (especially costly on web). Fall back to
    // watchById when the list is loading or misses this id — a list↔group
    // remount can emit a settled list before the row is visible again.
    final expensesAsync = ref.watch(expensesByGroupProvider(groupId));
    Expense? found;
    if (expensesAsync.hasValue) {
      for (final e in expensesAsync.requireValue) {
        if (e.id == expenseId) {
          found = e;
          break;
        }
      }
    }
    final AsyncValue<Expense?> expenseAsync = found != null
        ? AsyncValue.data(found)
        : ref.watch(futureExpenseProvider(expenseId));
    final participantsAsync = ref.watch(participantsByGroupProvider(groupId));
    final groupAsync = ref.watch(futureGroupProvider(groupId));
    final tagsAsync = ref.watch(tagsByGroupProvider(groupId));

    return expenseAsync.when(
      data: (expense) {
        if (expense == null || expense.groupId != groupId) {
          // In-stack (e.g. just deleted): pop back. Cold deep link: error → home.
          if (routerCanPop(context)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted || !routerCanPop(context)) return;
              if (GoRouter.maybeOf(context) != null) {
                context.pop();
              } else {
                Navigator.of(context).pop();
              }
            });
            return const SizedBox.shrink();
          }
          return const MissingRoutePage(
            titleKey: 'expense_not_found',
            messageKey: 'expense_not_found_message',
            asBody: true,
          );
        }
        return participantsAsync.when(
          data: (participants) {
            // Wait for group so personal lists don't briefly flash Paid By/Split.
            final group = groupAsync.asData?.value;
            if (group == null && groupAsync.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }
            final nameOf = {for (final p in participants) p.id: p.name};
            final avatarOf = {for (final p in participants) p.id: p.avatarId};
            final customTags = tagsAsync.asData?.value ?? const <ExpenseTag>[];
            final isPersonal = group?.isPersonal == true;
            final groupCurrencyCode = group?.currencyCode;
            final useGroupCurrency =
                groupCurrencyCode != null &&
                groupCurrencyCode.isNotEmpty &&
                expense.currencyCode != groupCurrencyCode;
            final totalCents = useGroupCurrency
                ? expense.effectiveBaseAmountCents
                : expense.amountCents;
            final displayCurrencyCode = useGroupCurrency
                ? groupCurrencyCode
                : expense.currencyCode;
            final isTransfer =
                expense.transactionType == TransactionType.transfer;
            final paymentSnapshot = expense.paymentDestinationSnapshot;
            final householdSnapshot = HouseholdSplitSnapshot.fromJsonString(
              expense.householdSplitSnapshotJson,
            );
            // A group's current setting must not rewrite the presentation of
            // an older participant-only expense.  The immutable snapshot is
            // the source of truth for household-aware detail rows.
            final householdEnabled = householdSnapshot != null;
            // Personal lists are single-person: "who paid" / split of self is noise.
            final showPeopleSections = !isPersonal || isTransfer;
            final hasDescription =
                expense.description != null &&
                expense.description!.trim().isNotEmpty;
            final hasLineItems =
                expense.lineItems != null && expense.lineItems!.isNotEmpty;
            final shares = _participantShares(
              expense,
              participants,
              nameOf,
              avatarOf,
              useGroupCurrency ? groupCurrencyCode : null,
              householdEnabled: householdEnabled,
              householdSnapshot: householdSnapshot,
            );
            final showSplit =
                showPeopleSections &&
                shares.isNotEmpty &&
                (isTransfer ||
                    shares.length > 1 ||
                    shares.first.participantId != expense.payerParticipantId ||
                    (householdEnabled &&
                        shares.any(
                          (share) =>
                              share.directUnitCount > 1 || share.hasChildren,
                        )));
            final header = ExpenseDetailBodyHeader(
              expense: expense,
              use24HourFormat: ref.watch(use24HourFormatProvider),
              customTags: customTags,
              amountCents: totalCents,
              displayCurrencyCode: displayCurrencyCode,
              showOriginalCurrency: useGroupCurrency,
              fromName: nameOf[expense.payerParticipantId],
              toName: expense.toParticipantId == null
                  ? null
                  : nameOf[expense.toParticipantId!],
            );

            final children = <Widget>[
              header,
              if (hasDescription) ...[
                const SizedBox(height: 20),
                _DetailSection(
                  label: 'expense_description'.tr(),
                  child: SafaehUserText(
                    expense.description!.trim(),
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(height: 1.45),
                  ),
                ),
              ],
              if (expense.location != null) ...[
                const SizedBox(height: 20),
                _DetailSection(
                  label: 'expense_location'.tr(),
                  trailing: _ExpenseLocationActions(
                    location: expense.location!,
                  ),
                  child: _ExpenseLocationDetail(location: expense.location!),
                ),
              ],
              if (hasLineItems) ...[
                const SizedBox(height: 16),
                _DetailSection(
                  label: 'bill_breakdown'.tr(),
                  child: Column(
                    children: [
                      for (var i = 0; i < expense.lineItems!.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 20,
                            color: Theme.of(context).colorScheme.outlineVariant
                                .withValues(alpha: 0.5),
                          ),
                        _LineItemRow(
                          description:
                              expense.lineItems![i].description.trim().isEmpty
                              ? 'item_description'.tr()
                              : expense.lineItems![i].description.trim(),
                          amountCents:
                              useGroupCurrency && expense.amountCents > 0
                              ? (expense.lineItems![i].amountCents *
                                        expense.effectiveBaseAmountCents /
                                        expense.amountCents)
                                    .round()
                              : expense.lineItems![i].amountCents,
                          currencyCode: displayCurrencyCode,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (showPeopleSections) ...[
                const SizedBox(height: 20),
                SafaehSectionHeader(label: _payerSectionLabel(expense)),
                const SizedBox(height: 10),
                _PersonCard(
                  name:
                      nameOf[expense.payerParticipantId] ??
                      expense.payerParticipantId,
                  avatarId: avatarOf[expense.payerParticipantId],
                  emphasized: true,
                ),
                if (showSplit) ...[
                  const SizedBox(height: 20),
                  _SplitSectionHeader(
                    isTransfer: isTransfer,
                    splitType: expense.splitType,
                  ),
                  const SizedBox(height: 10),
                  ...shares.map(
                    (e) => Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: householdEnabled ? e.depth * 20.0 : 0,
                        bottom: 10,
                      ),
                      child: _PersonCard(
                        name: e.name,
                        avatarId: e.avatarId,
                        subtitle: e.detailSubtitle(householdEnabled),
                        amountCents: e.cents,
                        currencyCode: e.currencyCode,
                        amountWidget: AmountWithSecondaryDisplay(
                          amountCents: e.cents,
                          groupCurrencyCode: e.currencyCode,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
              if (isTransfer && paymentSnapshot != null) ...[
                const SizedBox(height: 20),
                _DetailSection(
                  label: 'payment_destination_recorded'.tr(),
                  child: Text(
                    [
                          paymentSnapshot.label,
                          paymentSnapshot.provider,
                          paymentSnapshot.maskedIdentifier,
                        ]
                        .whereType<String>()
                        .where((value) => value.isNotEmpty)
                        .join(' · '),
                  ),
                ),
              ],
              const SizedBox(height: 12),
            ];

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: children,
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(child: CircularProgressIndicator()),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: CircularProgressIndicator()),
    );
  }

  static String _payerSectionLabel(Expense expense) {
    switch (expense.transactionType) {
      case TransactionType.transfer:
        return 'from'.tr();
      case TransactionType.income:
        return 'received_by_label'.tr();
      case TransactionType.expense:
        return 'paid_by_label'.tr();
    }
  }

  static List<_ShareEntry> _participantShares(
    Expense expense,
    List<Participant> participants,
    Map<String, String> nameOf,
    Map<String, String?> avatarOf,
    String? groupCurrencyCode, {
    bool householdEnabled = false,
    HouseholdSplitSnapshot? householdSnapshot,
  }) {
    final useGroupCurrency =
        groupCurrencyCode != null &&
        groupCurrencyCode.isNotEmpty &&
        expense.currencyCode != groupCurrencyCode;
    final conversionFactor = useGroupCurrency && expense.amountCents > 0
        ? expense.effectiveBaseAmountCents / expense.amountCents
        : 1.0;
    final displayCode = useGroupCurrency
        ? groupCurrencyCode
        : expense.currencyCode;

    int toDisplayCents(int cents) {
      if (!useGroupCurrency) return cents;
      return (cents * conversionFactor).round();
    }

    if (expense.transactionType == TransactionType.transfer) {
      final toId = expense.toParticipantId;
      if (toId == null) return [];
      return [
        _ShareEntry(
          participantId: toId,
          name: nameOf[toId] ?? toId,
          avatarId: avatarOf[toId],
          cents: toDisplayCents(expense.amountCents),
          currencyCode: displayCode,
          percentLabel: null,
        ),
      ];
    }
    final shares = expense.splitShares;
    if (shares.isEmpty) return [];
    final included = participants
        .where((p) => shares.containsKey(p.id) && (shares[p.id] ?? 0) > 0)
        .toList();
    // Percent of what's shown (ignore orphan share keys for removed members).
    final totalShareCents = included.fold<int>(
      0,
      (sum, p) => sum + (shares[p.id] ?? 0),
    );
    final entries = included.map((p) {
      final cents = shares[p.id]!;
      final percent = totalShareCents > 0
          ? ((cents * 100) / totalShareCents).round()
          : null;
      return _ShareEntry(
        participantId: p.id,
        name: nameOf[p.id] ?? p.id,
        avatarId: avatarOf[p.id] ?? p.avatarId,
        cents: toDisplayCents(cents),
        currencyCode: displayCode,
        percentLabel: percent != null ? '$percent%' : null,
        directUnitCount: householdEnabled
            ? (householdSnapshot?.includedUnitCounts[p.id] ??
                  p.directHouseholdSize)
            : 1,
      );
    }).toList();
    if (!householdEnabled || entries.length < 2) return entries;
    return _orderShareEntries(
      entries,
      participants,
      parentParticipantIds: householdSnapshot?.parentParticipantIds,
    );
  }
}

List<_ShareEntry> _orderShareEntries(
  List<_ShareEntry> entries,
  List<Participant> participants, {
  Map<String, String?>? parentParticipantIds,
}) {
  final entryById = <String, _ShareEntry>{
    for (final entry in entries) entry.participantId: entry,
  };
  final participantById = <String, Participant>{
    for (final participant in participants) participant.id: participant,
  };
  final originalIndex = <String, int>{};
  for (var i = 0; i < entries.length; i++) {
    originalIndex[entries[i].participantId] = i;
  }
  final childrenByParent = <String, List<_ShareEntry>>{};
  final roots = <_ShareEntry>[];
  for (final entry in entries) {
    final parentId =
        parentParticipantIds?.containsKey(entry.participantId) == true
        ? parentParticipantIds![entry.participantId]
        : participantById[entry.participantId]?.parentParticipantId;
    if (parentId == null || !entryById.containsKey(parentId)) {
      roots.add(entry);
    } else {
      childrenByParent.putIfAbsent(parentId, () => []).add(entry);
    }
  }
  int compareEntries(_ShareEntry a, _ShareEntry b) {
    final aParticipant = participantById[a.participantId];
    final bParticipant = participantById[b.participantId];
    final order = (aParticipant?.order ?? 0).compareTo(
      bParticipant?.order ?? 0,
    );
    return order != 0
        ? order
        : (originalIndex[a.participantId] ?? 0).compareTo(
            originalIndex[b.participantId] ?? 0,
          );
  }

  roots.sort(compareEntries);
  for (final children in childrenByParent.values) {
    children.sort(compareEntries);
  }

  final ordered = <_ShareEntry>[];
  final visited = <String>{};
  final totalById = <String, int>{};
  int totalUnits(_ShareEntry entry, Set<String> path) {
    final cached = totalById[entry.participantId];
    if (cached != null) return cached;
    if (!path.add(entry.participantId)) return 0;
    final children =
        childrenByParent[entry.participantId] ?? const <_ShareEntry>[];
    final total =
        entry.directUnitCount +
        children.fold<int>(0, (sum, child) => sum + totalUnits(child, path));
    path.remove(entry.participantId);
    totalById[entry.participantId] = total;
    return total;
  }

  void visit(_ShareEntry entry, int depth) {
    if (!visited.add(entry.participantId)) return;
    final children =
        childrenByParent[entry.participantId] ?? const <_ShareEntry>[];
    ordered.add(
      entry.copyWith(
        depth: depth,
        hasChildren: children.isNotEmpty,
        householdTotalCount: totalUnits(entry, <String>{}),
      ),
    );
    for (final child in children) {
      visit(child, depth + 1);
    }
  }

  for (final root in roots) {
    visit(root, 0);
  }
  // Keep malformed/cyclic local rows visible instead of silently omitting a
  // person's share.  Server-side hierarchy writes reject cycles.
  for (final entry in entries) {
    visit(entry, 0);
  }
  return ordered;
}

class _ShareEntry {
  final String participantId;
  final String name;
  final String? avatarId;
  final int cents;
  final String currencyCode;
  final String? percentLabel;
  final int directUnitCount;
  final int depth;
  final bool hasChildren;
  final int householdTotalCount;

  _ShareEntry({
    required this.participantId,
    required this.name,
    this.avatarId,
    required this.cents,
    required this.currencyCode,
    required this.percentLabel,
    this.directUnitCount = 1,
    this.depth = 0,
    this.hasChildren = false,
    this.householdTotalCount = 1,
  });

  _ShareEntry copyWith({
    int? depth,
    bool? hasChildren,
    int? householdTotalCount,
  }) => _ShareEntry(
    participantId: participantId,
    name: name,
    avatarId: avatarId,
    cents: cents,
    currencyCode: currencyCode,
    percentLabel: percentLabel,
    directUnitCount: directUnitCount,
    depth: depth ?? this.depth,
    hasChildren: hasChildren ?? this.hasChildren,
    householdTotalCount: householdTotalCount ?? this.householdTotalCount,
  );

  String? detailSubtitle(bool householdEnabled) {
    final labels = <String>[];
    if (percentLabel != null && percentLabel!.isNotEmpty) {
      labels.add(percentLabel!);
    }
    if (householdEnabled && (hasChildren || directUnitCount > 1)) {
      final peopleCount = hasChildren ? householdTotalCount : directUnitCount;
      labels.add(
        'household_people_count'.tr(namedArgs: {'count': '$peopleCount'}),
      );
    }
    return labels.isEmpty ? null : labels.join(' · ');
  }
}

class ExpenseDetailBodyHeader extends StatelessWidget {
  final Expense expense;
  final bool use24HourFormat;
  final List<ExpenseTag> customTags;
  final int? amountCents;
  final String? displayCurrencyCode;
  final bool showOriginalCurrency;
  final String? fromName;
  final String? toName;

  const ExpenseDetailBodyHeader({
    super.key,
    required this.expense,
    this.use24HourFormat = false,
    this.customTags = const [],
    this.amountCents,
    this.displayCurrencyCode,
    this.showOriginalCurrency = false,
    this.fromName,
    this.toName,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final accent = _accentForType(colorScheme, expense.transactionType);
    final icon = iconForExpenseTag(expense.tag, customTags);
    final categoryLabel = _categoryLabel(expense.tag, customTags);
    final typeLabel = _typeLabel(expense.transactionType);
    final subtle = context.safaehSubtleAccents;
    // Blend against the hero panel so chip contrast matches what the eye sees.
    final headerSurface = subtle
        ? colorScheme.surfaceContainerLow
        : Color.alphaBlend(
            accent.container.withValues(alpha: 0.55),
            colorScheme.surface,
          );
    final tagChrome = chromeForExpenseTag(
      expense.tag,
      brightness: theme.brightness,
      surface: headerSurface,
      customTags: customTags,
    );
    final dateFormat = use24HourFormat
        ? DateFormat('EEE, MMM d, yyyy').add_Hm()
        : DateFormat('EEE, MMM d, yyyy').add_jm();
    // Display in device timezone: stored date is UTC, convert for display.
    final localDate = expense.date.isUtc
        ? expense.date.toLocal()
        : expense.date;
    final cents = amountCents ?? expense.amountCents;
    final currency = displayCurrencyCode ?? expense.currencyCode;
    final imageUrls = expense.effectiveImageUrls;
    final typeChipBg = Color.alphaBlend(
      accent.color.withValues(alpha: subtle ? 0.08 : 0.14),
      colorScheme.surface,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: SafaehAccentSurfaces.panel(
        colorScheme,
        subtle: subtle,
        accentContainer: accent.container,
        accentBorder: accent.color,
        radius: 20,
      ),
      // Side-spread: title + meta on start, amount on end (list-tile rhythm).
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (categoryLabel != null) ...[
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: tagChrome.container,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: tagChrome.accent.withValues(alpha: 0.35),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(icon, size: 24, color: tagChrome.onContainer),
                    ),
                    const SizedBox(height: 6),
                    SafaehMetaChip(
                      label: categoryLabel,
                      background: tagChrome.container,
                      foreground: tagChrome.onContainer,
                      border: tagChrome.accent,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SafaehUserText(
                      expenseDisplayTitle(
                        expense,
                        fromName: fromName,
                        toName: toName,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        letterSpacing: -0.3,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      dateFormat.format(localDate),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (typeLabel != null) ...[
                      const SizedBox(height: 8),
                      SafaehMetaChip(
                        label: typeLabel,
                        background: typeChipBg,
                        foreground: readableOnBackground(
                          accent.color,
                          typeChipBg,
                        ),
                        border: accent.color,
                        compact: true,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AmountWithSecondaryDisplay(
                    amountCents: cents,
                    groupCurrencyCode: currency,
                    primaryStyle: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: colorScheme.onSurface,
                    ),
                    secondaryStyle: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                    secondaryOnSameRow: false,
                  ),
                  if (showOriginalCurrency &&
                      expense.currencyCode != currency) ...[
                    const SizedBox(height: 2),
                    Text(
                      CurrencyFormatter.formatCents(
                        expense.amountCents,
                        expense.currencyCode,
                      ),
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (imageUrls.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ReceiptThumbnailStrip(urls: imageUrls),
          ],
        ],
      ),
    );
  }

  static ({Color color, Color container}) _accentForType(
    ColorScheme scheme,
    TransactionType type,
  ) {
    switch (type) {
      case TransactionType.income:
        return (color: scheme.tertiary, container: scheme.tertiaryContainer);
      case TransactionType.transfer:
        return (color: scheme.secondary, container: scheme.secondaryContainer);
      case TransactionType.expense:
        return (color: scheme.primary, container: scheme.primaryContainer);
    }
  }

  static String? _categoryLabel(String? tagId, List<ExpenseTag> customTags) {
    if (tagId == null || tagId.isEmpty) return null;
    for (final preset in presetCategoryTags) {
      if (preset.id == tagId) return 'category_${preset.id}'.tr();
    }
    final custom = customTags.where((t) => t.id == tagId).firstOrNull;
    return custom?.label ?? tagId;
  }

  static String? _typeLabel(TransactionType type) {
    switch (type) {
      case TransactionType.expense:
        // Default type — avoid cluttering every detail with "Expenses".
        return null;
      case TransactionType.income:
        return 'income'.tr();
      case TransactionType.transfer:
        return 'transfer'.tr();
    }
  }
}

/// Compact receipt strip shown in the expense header card.
class _ReceiptThumbnailStrip extends StatelessWidget {
  final List<String> urls;

  const _ReceiptThumbnailStrip({required this.urls});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Claim horizontal drags (including at scroll edges) so the expense-detail
    // page swipe does not steal gestures from the photo strip.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (_) {},
      onHorizontalDragEnd: (_) {},
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < urls.length; i++)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  end: i == urls.length - 1 ? 0 : 8,
                ),
                child: GestureDetector(
                  onTap: () => showExpenseImageFullScreen(context, urls[i]),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.55,
                        ),
                      ),
                      boxShadow: UiPerf.preferCheapShadows
                          ? null
                          : [
                              BoxShadow(
                                color: theme.colorScheme.shadow.withValues(
                                  alpha: 0.08,
                                ),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: buildExpenseImageView(
                      context,
                      urls[i],
                      width: 92,
                      maxHeight: 92,
                      padding: EdgeInsets.zero,
                      borderRadius: BorderRadius.circular(12),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SplitSectionHeader extends StatelessWidget {
  final bool isTransfer;
  final SplitType splitType;

  const _SplitSectionHeader({
    required this.isTransfer,
    required this.splitType,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = isTransfer ? 'to'.tr() : 'split'.tr();
    final typeLabel = isTransfer ? null : _splitTypeLabel(splitType);
    return SafaehSectionHeader(
      label: title,
      trailing: typeLabel == null
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer.withValues(
                  alpha: 0.65,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                typeLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
    );
  }

  static String _splitTypeLabel(SplitType type) {
    switch (type) {
      case SplitType.equal:
        return 'equal'.tr();
      case SplitType.parts:
        return 'parts'.tr();
      case SplitType.amounts:
        return 'amounts'.tr();
    }
  }
}

class _DetailSection extends StatelessWidget {
  final String label;
  final Widget? trailing;
  final Widget child;

  const _DetailSection({
    required this.label,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SafaehSectionHeader(label: label, trailing: trailing),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _LineItemRow extends StatelessWidget {
  final String description;
  final int amountCents;
  final String currencyCode;

  const _LineItemRow({
    required this.description,
    required this.amountCents,
    required this.currencyCode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SafaehUserText(description, style: theme.textTheme.bodyMedium),
        ),
        const SizedBox(width: 12),
        Text(
          CurrencyFormatter.formatCents(amountCents, currencyCode),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

class _PersonCard extends StatelessWidget {
  final String name;
  final String? avatarId;
  final String? subtitle;
  final int? amountCents;
  final String? currencyCode;
  final bool emphasized;

  /// When set, shown instead of the default formatted amount (e.g. [AmountWithSecondaryDisplay]).
  final Widget? amountWidget;

  const _PersonCard({
    required this.name,
    this.avatarId,
    this.subtitle,
    this.amountCents,
    this.currencyCode,
    this.amountWidget,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final trailing =
        amountWidget ??
        (amountCents != null && currencyCode != null
            ? Text(
                CurrencyFormatter.formatCents(amountCents!, currencyCode!),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.primary,
                ),
              )
            : null);

    final subtle = context.safaehSubtleAccents;
    final showAccent = emphasized && !subtle;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: showAccent
            ? SafaehAccentSurfaces.emphasizedFill(colorScheme, subtle: false)
            : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: showAccent
              ? SafaehAccentSurfaces.emphasizedBorder(
                  colorScheme,
                  subtle: false,
                )
              : colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          ParticipantAvatar(
            name: name,
            avatarId: avatarId,
            backgroundColor: showAccent
                ? colorScheme.primary.withValues(alpha: 0.16)
                : colorScheme.secondaryContainer.withValues(alpha: 0.7),
            foregroundColor: showAccent
                ? colorScheme.primary
                : colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SafaehUserText(
                  name,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.8,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      subtitle!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _ExpenseLocationActions extends StatelessWidget {
  final ExpenseLocation location;

  const _ExpenseLocationActions({required this.location});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: () => openInExternalMaps(
            latitude: location.latitude,
            longitude: location.longitude,
            label: location.label,
          ),
          tooltip: 'expense_location_open_in_maps'.tr(),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          icon: const Icon(Icons.map_outlined, size: 20),
        ),
        IconButton(
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(
                text: ExpenseLocation.formatCoordinates(
                  location.latitude,
                  location.longitude,
                ),
              ),
            );
            if (context.mounted) {
              context.showToast('expense_location_copied'.tr());
            }
          },
          tooltip: 'expense_location_copy_coordinates'.tr(),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          icon: const Icon(Icons.copy_outlined, size: 20),
        ),
      ],
    );
  }
}

class _ExpenseLocationDetail extends StatelessWidget {
  final ExpenseLocation location;

  const _ExpenseLocationDetail({required this.location});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpenseMapPreview(
          location: location,
          height: 160,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ExpenseLocationPickerPage(
                  initial: location,
                  readOnly: true,
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        SafaehUserText(
          location.label,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}
