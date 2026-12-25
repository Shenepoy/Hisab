import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/currency_helpers.dart';
import '../../../core/utils/expense_totals.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../domain/domain.dart';
import '../providers/groups_provider.dart';

/// What a personal list has spent and, when it has a budget, what is left.
///
/// Counts every expense in the list. Search and filters below it do not change
/// these amounts.
class PersonalBudgetSummary extends ConsumerWidget {
  const PersonalBudgetSummary({super.key, required this.group});

  final Group group;

  /// The budget in hundredths, the unit expenses use. Budgets are stored in the
  /// currency's own minor unit, which differs for currencies such as JPY and
  /// KWD.
  static int? budgetInLedgerUnits(Group group) {
    final budget = group.budgetAmountCents;
    if (budget == null || budget <= 0) return null;
    final divisor = CurrencyHelpers.divisorForDecimalDigits(
      CurrencyHelpers.fromCode(group.currencyCode)?.decimalDigits ?? 2,
    );
    return (budget * 100 / divisor).round();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenses = ref.watch(expensesByGroupProvider(group.id)).value;
    if (expenses == null) return const SizedBox.shrink();
    final spent = expenses.fold<int>(
      0,
      (sum, expense) => sum + contributionToExpenseTotal(expense),
    );
    final budget = budgetInLedgerUnits(group);
    final colors = Theme.of(context).colorScheme;
    final over = budget != null && spent > budget;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (budget != null)
                _metric(
                  context,
                  over ? 'budget_over' : 'budget_remaining',
                  (budget - spent).abs(),
                  color: over ? colors.error : colors.primary,
                ),
              _metric(context, 'budget_spent', spent),
              if (budget != null) _metric(context, 'my_budget', budget),
            ],
          ),
          if (budget != null) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (spent / budget).clamp(0.0, 1.0),
              minHeight: 2,
              borderRadius: BorderRadius.circular(2),
              color: over ? colors.error : colors.primary,
              backgroundColor: colors.secondaryContainer,
              semanticsLabel: 'my_budget'.tr(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metric(
    BuildContext context,
    String labelKey,
    int amountCents, {
    Color? color,
  }) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      key: ValueKey('personal_$labelKey'),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(labelKey.tr(), maxLines: 1, style: text.bodyMedium),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: AmountText(
                CurrencyFormatter.formatCents(amountCents, group.currencyCode),
                style: text.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
