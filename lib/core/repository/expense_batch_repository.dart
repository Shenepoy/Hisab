import '../../domain/domain.dart';

/// A reviewed edit, or a reviewed deletion when `after` is null.
typedef ExpenseBatchChange = ({Expense before, Expense? after});

class ExpenseBatchConflict implements Exception {
  const ExpenseBatchConflict(this.expense);

  final Expense expense;
}

class ExpenseBatchAccessDenied implements Exception {
  const ExpenseBatchAccessDenied();
}

abstract interface class IExpenseBatchRepository {
  /// Saves edits or deletions from one list in a single local transaction.
  Future<void> commitBatch(List<ExpenseBatchChange> changes);
}

bool canBatchChangeExpenses(Group group, GroupRole? role) =>
    !group.isArchived &&
    !group.isSettlementFrozen &&
    (group.ownerId == null ||
        role == GroupRole.owner ||
        role == GroupRole.admin ||
        (role == GroupRole.member && group.allowMemberAddExpense));
