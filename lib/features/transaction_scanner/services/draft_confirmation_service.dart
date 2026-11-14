import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:uuid/uuid.dart';

import '../../../core/repository/expense_repository.dart';
import '../../../core/repository/group_member_repository.dart';
import '../../../core/repository/group_repository.dart';
import '../../../core/repository/participant_repository.dart';
import '../../../domain/domain.dart';
import '../domain/draft_transaction.dart';
import '../domain/scanner_category_rule.dart';
import '../domain/scanner_notification_log.dart';
import '../domain/transaction_intent.dart';
import '../repository/scanner_repository.dart';
import '../utils/scanner_destination.dart';
import 'transaction_parser.dart';

const _uuid = Uuid();

/// Field overrides chosen by the user on the review screen.
class DraftConfirmOverrides {
  final String? targetGroupId;
  final String? merchant;
  final int? amountCents;
  final String? currencyCode;
  final int? convertedAmountCents;
  final String? convertedCurrencyCode;
  final String? place;
  final String? category;
  final ScannerTransactionIntent? intent;

  const DraftConfirmOverrides({
    this.targetGroupId,
    this.merchant,
    this.amountCents,
    this.currencyCode,
    this.convertedAmountCents,
    this.convertedCurrencyCode,
    this.place,
    this.category,
    this.intent,
  });

  static const none = DraftConfirmOverrides();
}

/// Turns reviewed drafts into real expenses and keeps the log in step.
class DraftConfirmationService {
  final ScannerRepository _scannerRepo;
  final IGroupRepository _groupRepo;
  final IParticipantRepository _participantRepo;
  final IGroupMemberRepository _groupMemberRepo;
  final IExpenseRepository _expenseRepo;
  final String? Function() _currentUserId;
  final String Function() _defaultGroupId;
  final ScannerTransactionIntent Function() _defaultIntent;

  DraftConfirmationService({
    required ScannerRepository scannerRepo,
    required IGroupRepository groupRepo,
    required IParticipantRepository participantRepo,
    required IGroupMemberRepository groupMemberRepo,
    required IExpenseRepository expenseRepo,
    required String? Function() currentUserId,
    required String Function() defaultGroupId,
    required ScannerTransactionIntent Function() defaultIntent,
  }) : _scannerRepo = scannerRepo,
       _groupRepo = groupRepo,
       _participantRepo = participantRepo,
       _groupMemberRepo = groupMemberRepo,
       _expenseRepo = expenseRepo,
       _currentUserId = currentUserId,
       _defaultGroupId = defaultGroupId,
       _defaultIntent = defaultIntent;

  /// Confirm a draft and create a real expense in the chosen group.
  ///
  /// Returns `false` when the expense could not be created.
  Future<bool> confirm(
    String draftId, {
    DraftConfirmOverrides overrides = DraftConfirmOverrides.none,
  }) async {
    try {
      final draft = await _scannerRepo.getDraftById(draftId);
      if (draft == null) {
        throw StateError('Draft $draftId not found');
      }

      final sender = await _scannerRepo.getSenderRuleByPackage(
        draft.senderPackage,
      );
      final groups = await _groupRepo.getAll();
      final groupId = resolveScannerDestination(
        explicitGroupId: overrides.targetGroupId,
        senderTargetGroupId: sender?.targetGroupId,
        draftTargetGroupId: draft.targetGroupId,
        defaultGroupId: _defaultGroupId(),
        groups: groups,
      );
      if (groupId == null) {
        Log.warning('No destination group found for scanner draft confirm');
        return false;
      }

      final group = groups.where((g) => g.id == groupId).firstOrNull;
      if (group == null) return false;

      final currentUserId = _currentUserId();
      final isOwner = group.ownerId != null && group.ownerId == currentUserId;
      if (!canAddScannerExpense(group, isOwner: isOwner)) {
        Log.warning('Cannot add scanner expense to group $groupId');
        return false;
      }

      final participants = (await _participantRepo.getByGroupId(groupId))
          .where((p) => p.leftAt == null)
          .toList();
      if (participants.isEmpty) {
        Log.warning('No participant in group $groupId');
        return false;
      }

      final payerId = await _resolvePayer(groupId, participants, currentUserId);

      final merchant =
          overrides.merchant ?? draft.merchantName ?? draft.displayTitle;
      final cents = overrides.amountCents ?? draft.amountCents;
      final currencyCode = overrides.currencyCode ?? draft.currencyCode;
      final convertedAmountCents =
          overrides.convertedAmountCents ?? draft.convertedAmountCents;
      final convertedCurrencyCode =
          overrides.convertedCurrencyCode ?? draft.convertedCurrencyCode;
      final place = overrides.place ?? draft.placeName;
      final category = overrides.category ?? draft.merchantCategory;
      final intent = overrides.intent ?? draft.intent;
      if (intent.isPending || intent == ScannerTransactionIntent.auto) {
        Log.warning('Scanner draft requires a concrete transaction intent');
        return false;
      }

      final signedCents = intent.signedAmount(cents);
      final absCents = signedCents.abs();
      final hasGroupCurrencyConversion =
          convertedAmountCents != null &&
          convertedAmountCents != 0 &&
          convertedCurrencyCode == group.currencyCode;
      final baseAmountCents = hasGroupCurrencyConversion
          ? convertedAmountCents.abs()
          : null;
      final exchangeRate = hasGroupCurrencyConversion
          ? currencyCode == group.currencyCode
                ? 1.0
                : cents.abs() / convertedAmountCents.abs()
          : 1.0;
      final shares = equalSplitShares(
        participants.map((p) => p.id).toList(),
        absCents,
      );

      if (category != null &&
          merchant.isNotEmpty &&
          category != draft.merchantCategory) {
        await _scannerRepo.upsertCategoryRule(
          ScannerCategoryRule(
            id: _uuid.v4(),
            merchantPattern: merchant,
            categoryId: category,
            source: CategoryRuleSource.learned,
            createdAt: DateTime.now(),
          ),
        );
      }

      final expense = Expense(
        id: '',
        groupId: groupId,
        payerParticipantId: payerId,
        amountCents: absCents,
        currencyCode: currencyCode,
        exchangeRate: exchangeRate,
        baseAmountCents: baseAmountCents,
        title: merchant,
        description: scannerExpenseDescription(
          place: place,
          locationAddress: draft.latitude != null && draft.longitude != null
              ? null
              : draft.locationAddress,
        ),
        date: draft.transactionDate,
        splitType: SplitType.equal,
        splitShares: shares,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        transactionType: signedCents < 0
            ? TransactionType.income
            : TransactionType.expense,
        tag: category,
        location: draft.latitude != null && draft.longitude != null
            ? ExpenseLocation(
                latitude: draft.latitude!,
                longitude: draft.longitude!,
                address: draft.locationAddress,
                source: ExpenseLocationSource.scanner,
              )
            : null,
      );

      final expenseId = await _expenseRepo.create(expense);
      await _scannerRepo.updateDraftStatus(
        draftId,
        DraftStatus.confirmed,
        createdExpenseId: expenseId,
      );
      await _scannerRepo.updateLogOutcomeForDraft(
        draftId,
        ScannerLogOutcome.added,
        createdExpenseId: expenseId,
        targetGroupId: groupId,
      );
      return true;
    } catch (e, st) {
      Log.error('Failed to confirm draft $draftId', error: e, stackTrace: st);
      return false;
    }
  }

  Future<String> _resolvePayer(
    String groupId,
    List<Participant> participants,
    String? currentUserId,
  ) async {
    var payerId = participants
        .where((p) => currentUserId != null && p.userId == currentUserId)
        .firstOrNull
        ?.id;
    if (payerId == null && currentUserId != null) {
      final member = await _groupMemberRepo.getMyMember(groupId);
      final pid = member?.participantId;
      if (pid != null && participants.any((p) => p.id == pid)) {
        payerId = pid;
      }
    }
    return payerId ?? participants.first.id;
  }

  Future<void> dismiss(String draftId) async {
    await _scannerRepo.updateDraftStatus(draftId, DraftStatus.dismissed);
    await _scannerRepo.updateLogOutcomeForDraft(
      draftId,
      ScannerLogOutcome.dismissed,
    );
  }

  /// Creates a pending draft from an ignored history row that still carries
  /// an amount.
  Future<DraftTransaction?> promoteLog(ScannerNotificationLog log) async {
    if (log.amountCents == null || log.amountCents == 0) return null;
    final now = DateTime.now();
    final draft = await _scannerRepo.insertDraft(
      DraftTransaction(
        id: _uuid.v4(),
        targetGroupId: log.targetGroupId,
        amountCents: log.amountCents!,
        currencyCode: log.currencyCode ?? 'SAR',
        convertedAmountCents: log.convertedAmountCents,
        convertedCurrencyCode: log.convertedCurrencyCode,
        conversionRate: log.conversionRate,
        feeAmountCents: log.feeAmountCents,
        feeCurrencyCode: log.feeCurrencyCode,
        intent: TransactionParser.inferIntent(
          log.rawText,
          defaultIntent: _defaultIntent(),
        ),
        merchantName: log.merchantName,
        placeName: log.placeName,
        latitude: log.latitude,
        longitude: log.longitude,
        locationAddress: log.locationAddress,
        transactionDate: log.postedAt,
        capturedAt: log.capturedAt,
        rawNotificationText: log.rawText,
        senderPackage: log.senderPackage,
        senderTitle: log.senderTitle,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await _scannerRepo.updateLog(
      log.copyWith(
        outcome: ScannerLogOutcome.pending,
        draftId: draft.id,
        updatedAt: now,
      ),
    );
    return draft;
  }
}

/// Expense description built from the parsed place and captured address.
String? scannerExpenseDescription({
  required String? place,
  required String? locationAddress,
}) {
  final values = <String>[];
  final placeText = place?.trim();
  final addressText = locationAddress?.trim();
  if (placeText != null && placeText.isNotEmpty) values.add(placeText);
  if (addressText != null &&
      addressText.isNotEmpty &&
      addressText != placeText) {
    values.add(addressText);
  }
  return values.isEmpty ? null : values.join('\n');
}
