import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/responsive_sheet.dart';
import '../../../core/repository/expense_batch_repository.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/user_text.dart';
import 'local_expense_batch_action.dart';
import '../../../domain/domain.dart';
import '../../groups/providers/group_analytics_provider.dart';
import '../constants/expense_form_constants.dart';

Future<Set<String>?> showExpenseBatchEditor(
  BuildContext context, {
  required List<Expense> expenses,
  required List<ExpenseTag> categories,
  required List<Participant> payers,
  required Map<String, String> names,
  required String listCurrency,
  required Future<void> Function(List<ExpenseBatchChange>) commit,
}) => showResponsiveSheet<Set<String>>(
  context: context,
  title: 'bulk_expense_edit_title'.tr(),
  maxWidth: 610,
  enableDrag: false,
  showDragHandle: false,
  child: _ExpenseBatchEditor(
    expenses: expenses,
    categories: categories,
    payers: payers,
    names: names,
    listCurrency: listCurrency,
    commit: commit,
  ),
);

Future<Set<String>?> showExpenseBatchReview(
  BuildContext context, {
  required List<ExpenseBatchChange> changes,
  required Map<String, String> names,
  required List<ExpenseTag> categories,
  required String listCurrency,
  required Future<void> Function(List<ExpenseBatchChange>) commit,
}) {
  if (changes.isEmpty) return Future.value(null);
  final deleting = changes.first.after == null;
  return showResponsiveSheet<Set<String>>(
    context: context,
    title: (deleting ? 'bulk_expense_delete_title' : 'bulk_expense_edit_review')
        .tr(),
    maxWidth: 610,
    enableDrag: false,
    showDragHandle: false,
    child: _ExpenseBatchReview(
      changes: changes,
      names: names,
      categories: categories,
      listCurrency: listCurrency,
      commit: commit,
    ),
  );
}

bool hasBulkExpenseChanges(Expense before, Expense after) =>
    before.title != after.title ||
    before.tag != after.tag ||
    (before.description ?? '') != (after.description ?? '') ||
    !before.date.isAtSameMomentAs(after.date) ||
    before.payerParticipantId != after.payerParticipantId;

String _category(String? id, List<ExpenseTag> categories) {
  if (id == null || id.isEmpty) return 'analytics_untagged'.tr();
  final label = resolveTagLabel(id, categories);
  return label.startsWith('category_') ? label.tr() : label;
}

String _dateLabel(BuildContext context, DateTime value) =>
    MaterialLocalizations.of(context).formatMediumDate(value.toLocal());

enum _NotesMode {
  keep('bulk_expense_keep'),
  append('bulk_expense_notes_append'),
  replace('bulk_expense_notes_replace'),
  clear('bulk_expense_notes_clear');

  const _NotesMode(this.label);
  final String label;
}

class _ExpenseBatchEditor extends StatefulWidget {
  const _ExpenseBatchEditor({
    required this.expenses,
    required this.categories,
    required this.payers,
    required this.names,
    required this.commit,
    required this.listCurrency,
  });

  final List<Expense> expenses;
  final List<ExpenseTag> categories;
  final List<Participant> payers;
  final Map<String, String> names;
  final String listCurrency;
  final Future<void> Function(List<ExpenseBatchChange>) commit;

  @override
  State<_ExpenseBatchEditor> createState() => _ExpenseBatchEditorState();
}

class _ExpenseBatchEditorState extends State<_ExpenseBatchEditor> {
  final _title = TextEditingController();
  final _notes = TextEditingController();
  String? _tag, _payer;
  DateTime? _day;
  _NotesMode _notesMode = _NotesMode.keep;
  List<ExpenseBatchChange>? _review;
  final _excluded = <String>{};
  final _stale = <String>{};

  bool get _needsNotesText =>
      _notesMode == _NotesMode.append || _notesMode == _NotesMode.replace;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  List<ExpenseBatchChange> _drafts() {
    final title = _title.text.trim();
    final notes = _notes.text.trim();
    final selectedDay = _day;
    final changes = <ExpenseBatchChange>[];
    for (final before in widget.expenses) {
      final previousNotes = before.description ?? '';
      final description = switch (_notesMode) {
        _NotesMode.keep => before.description,
        _NotesMode.append ||
        _NotesMode.replace when notes.isEmpty => before.description,
        _NotesMode.append when previousNotes.isEmpty => notes,
        _NotesMode.append => '$previousNotes\n$notes',
        _NotesMode.replace => notes,
        _NotesMode.clear => '',
      };
      final time = before.date.toLocal();
      final after = before.copyWith(
        title: title.isEmpty ? null : title,
        description: description,
        tag: _tag,
        clearTag: _tag?.isEmpty == true,
        payerParticipantId: _payer?.isNotEmpty == true ? _payer : null,
        date: selectedDay == null
            ? null
            : DateTime(
                selectedDay.year,
                selectedDay.month,
                selectedDay.day,
                time.hour,
                time.minute,
                time.second,
                time.millisecond,
                time.microsecond,
              ),
      );
      if (hasBulkExpenseChanges(before, after)) {
        changes.add((before: before, after: after));
      }
    }
    return changes;
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final first = widget.expenses
        .map((item) => item.date.toLocal())
        .fold(
          DateTime(today.year - 5, today.month, today.day),
          (first, date) =>
              date.isBefore(first) ? DateUtils.dateOnly(date) : first,
        );
    final last = widget.expenses
        .map((item) => item.date.toLocal())
        .fold(
          today,
          (last, date) => date.isAfter(last) ? DateUtils.dateOnly(date) : last,
        );
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? today,
      firstDate: first,
      lastDate: last,
      helpText: 'bulk_expense_pick_date'.tr(),
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  DropdownMenuItem<String> _option(String value, String label) =>
      DropdownMenuItem(
        value: value,
        child: UserText(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      );

  @override
  Widget build(BuildContext context) {
    if (_review case final drafts?) {
      return _ExpenseBatchReview(
        changes: drafts,
        names: widget.names,
        categories: widget.categories,
        listCurrency: widget.listCurrency,
        commit: widget.commit,
        excluded: _excluded,
        stale: _stale,
        onBack: () => setState(() => _review = null),
      );
    }
    final categories = {
      for (final tag in presetExpenseTags) tag.id: 'category_${tag.id}'.tr(),
      for (final tag in widget.categories) tag.id: tag.label,
    };
    final validNotes = !_needsNotesText || _notes.text.trim().isNotEmpty;
    final changes = _drafts();
    final summaryStyle = Theme.of(context).textTheme.bodySmall;
    const keep = '__hisab_keep__';
    return LocalExpenseBatchAction<List<ExpenseBatchChange>>(
      actionLabel: validNotes && changes.isNotEmpty
          ? 'bulk_expense_review_count'.tr(args: [changes.length.toString()])
          : 'bulk_expense_review'.tr(),
      buttonKey: const ValueKey('bulk_expense_preview'),
      enabled: changes.isNotEmpty && validNotes,
      secondaryAction: _cancelBatch(context),
      onSubmit: () => changes,
      onCompleted: (drafts) => setState(() => _review = drafts),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'bulk_expense_selected'.tr(
              args: [widget.expenses.length.toString()],
            ),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Text('bulk_expense_edit_fields_hint'.tr(), style: summaryStyle),
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('bulk_expense_title'),
            controller: _title,
            maxLength: 500,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'title'.tr(),
              hintText: 'bulk_expense_keep'.tr(),
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const ValueKey('bulk_expense_category'),
            initialValue: _tag ?? keep,
            isExpanded: true,
            decoration: InputDecoration(labelText: 'category'.tr()),
            items: [
              _option(keep, 'bulk_expense_keep'.tr()),
              _option('', 'bulk_expense_clear_category'.tr()),
              for (final entry in categories.entries)
                _option(entry.key, entry.value),
            ],
            onChanged: (value) =>
                setState(() => _tag = value == keep ? null : value),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(
              _day == null
                  ? 'bulk_expense_pick_date'.tr()
                  : _dateLabel(context, _day!),
            ),
            subtitle: Text('bulk_expense_keep_time'.tr()),
            onTap: _pickDate,
            trailing: _day == null
                ? null
                : IconButton(
                    tooltip: 'clear'.tr(),
                    onPressed: () => setState(() => _day = null),
                    icon: const Icon(Icons.close),
                  ),
          ),
          if (widget.payers.isNotEmpty) ...[
            const SizedBox(height: 4),
            DropdownButtonFormField<String>(
              initialValue: _payer ?? keep,
              isExpanded: true,
              decoration: InputDecoration(labelText: 'paid_by_label'.tr()),
              items: [
                _option(keep, 'bulk_expense_keep'.tr()),
                for (final payer in widget.payers)
                  _option(payer.id, payer.name),
              ],
              onChanged: (value) =>
                  setState(() => _payer = value == keep ? null : value),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<_NotesMode>(
            initialValue: _notesMode,
            isExpanded: true,
            decoration: InputDecoration(labelText: 'bulk_expense_notes'.tr()),
            items: [
              for (final option in _NotesMode.values)
                DropdownMenuItem(value: option, child: Text(option.label.tr())),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _notesMode = value);
            },
          ),
          if (_needsNotesText) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'bulk_expense_notes'.tr(),
                helperText: 'bulk_expense_notes_text_required'.tr(),
                helperMaxLines: 2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExpenseBatchReview extends StatefulWidget {
  const _ExpenseBatchReview({
    required this.changes,
    required this.names,
    required this.categories,
    required this.commit,
    required this.listCurrency,
    this.excluded,
    this.stale,
    this.onBack,
  });

  final List<ExpenseBatchChange> changes;
  final Map<String, String> names;
  final List<ExpenseTag> categories;
  final String listCurrency;
  final Future<void> Function(List<ExpenseBatchChange>) commit;
  final Set<String>? excluded, stale;
  final VoidCallback? onBack;

  @override
  State<_ExpenseBatchReview> createState() => _ExpenseBatchReviewState();
}

class _ExpenseBatchReviewState extends State<_ExpenseBatchReview> {
  late final _excluded = widget.excluded ?? <String>{};
  late final _stale = widget.stale ?? <String>{};

  bool _includes(String id) => !_excluded.contains(id) && !_stale.contains(id);

  @override
  Widget build(BuildContext context) {
    final deleting = widget.changes.first.after == null;
    final checked = widget.changes
        .where((change) => _includes(change.before.id))
        .toList();
    final eligible = [
      for (final change in widget.changes)
        if (!_stale.contains(change.before.id)) change.before.id,
    ];
    final allChecked = checked.length == eligible.length;
    final totals = <String, int>{};
    if (deleting) {
      for (final change in checked) {
        final expense = change.before;
        totals.update(
          expense.currencyCode,
          (amount) => amount + expense.amountCents,
          ifAbsent: () => expense.amountCents,
        );
      }
    }
    final withReceipts = checked
        .where((change) => change.before.effectiveImageUrls.isNotEmpty)
        .length;
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    final count = checked.length.toString();
    return LocalExpenseBatchAction<Set<String>>(
      actionLabel:
          (deleting ? 'bulk_expense_delete_count' : 'bulk_expense_save_count')
              .tr(args: [count]),
      buttonKey: const ValueKey('bulk_expense_confirm'),
      destructive: deleting,
      cooldownSeconds: deleting ? 3 : 0,
      enabled: checked.isNotEmpty,
      bodyOwnsScroll: true,
      secondaryAction: widget.onBack == null
          ? _cancelBatch(context)
          : IconButton.outlined(
              key: const ValueKey('bulk_expense_back_to_edit'),
              tooltip: 'bulk_expense_back_to_edit'.tr(),
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back),
            ),
      failureMessage: (error) => switch (error) {
        ExpenseBatchConflict() => 'bulk_expense_changed'.tr(),
        ExpenseBatchAccessDenied() => 'bulk_expense_access'.tr(),
        _ => null,
      },
      onSubmit: () async {
        try {
          await widget.commit(checked);
          return {for (final change in checked) change.before.id};
        } on ExpenseBatchConflict catch (error) {
          if (mounted) {
            setState(() {
              _stale.add(error.expense.id);
            });
          }
          rethrow;
        }
      },
      body: CustomScrollView(
        key: const ValueKey('bulk_expense_review_scroll'),
        primary: true,
        shrinkWrap: true,
        slivers: [
          SliverToBoxAdapter(
            child: Material(
              color: deleting
                  ? Color.alphaBlend(
                      color.error.withValues(alpha: .08),
                      color.surfaceContainerLow,
                    )
                  : color.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.onBack != null)
                      Text(
                        'bulk_expense_edit_review'.tr(),
                        style: theme.textTheme.titleMedium,
                      ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            'bulk_expense_included'.tr(
                              args: [count, widget.changes.length.toString()],
                            ),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        if (widget.changes.length > 1)
                          TextButton(
                            key: const ValueKey(
                              'bulk_expense_review_toggle_all',
                            ),
                            onPressed: eligible.isEmpty
                                ? null
                                : () => setState(() {
                                    if (allChecked) {
                                      _excluded.addAll(eligible);
                                    } else {
                                      _excluded.removeAll(eligible);
                                    }
                                  }),
                            child: Text(
                              (allChecked
                                      ? 'bulk_expense_review_deselect_all'
                                      : 'bulk_expense_review_select_all')
                                  .tr(),
                            ),
                          ),
                      ],
                    ),
                    if (deleting) ...[
                      Text(
                        'bulk_expense_permanent'.tr(),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: color.onSurfaceVariant,
                        ),
                      ),
                      if (totals.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final entry in totals.entries)
                              Chip(
                                label: Text(
                                  CurrencyFormatter.formatWithCode(
                                    entry.value,
                                    entry.key,
                                  ),
                                ),
                              ),
                            if (withReceipts > 0)
                              Text(
                                'bulk_expense_receipts'.tr(
                                  args: [withReceipts.toString()],
                                ),
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.only(top: 8),
            sliver: SliverList.separated(
              itemCount: widget.changes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) =>
                  _reviewRow(context, widget.changes[index]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewRow(BuildContext context, ExpenseBatchChange change) {
    final (:before, :after) = change;
    final stale = _stale.contains(before.id);
    final color = Theme.of(context).colorScheme;
    final updates = <(String, String, String)>[
      if (after != null) ...[
        if (before.title != after.title) ('title', before.title, after.title),
        if (before.tag != after.tag)
          (
            'category',
            _category(before.tag, widget.categories),
            _category(after.tag, widget.categories),
          ),
        if (!before.date.isAtSameMomentAs(after.date))
          (
            'date',
            _dateLabel(context, before.date),
            _dateLabel(context, after.date),
          ),
        if (before.payerParticipantId != after.payerParticipantId)
          (
            'paid_by_label',
            widget.names[before.payerParticipantId] ?? '',
            widget.names[after.payerParticipantId] ?? '',
          ),
        if ((before.description ?? '') != (after.description ?? ''))
          (
            'bulk_expense_notes',
            before.description ?? '',
            after.description ?? '',
          ),
      ],
    ];
    final included = _includes(before.id);
    return Material(
      color: color.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: CheckboxListTile(
        key: ValueKey('bulk_expense_review_${before.id}'),
        value: included,
        onChanged: stale
            ? null
            : (value) => setState(() {
                if (value == true) {
                  _excluded.remove(before.id);
                } else {
                  _excluded.add(before.id);
                }
              }),
        controlAffinity: ListTileControlAffinity.leading,
        title: UserText(
          before.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  CurrencyFormatter.formatWithCode(
                    before.amountCents,
                    before.currencyCode,
                  ),
                ),
                if (before.baseAmountCents case final converted?
                    when before.currencyCode != widget.listCurrency)
                  Text(
                    CurrencyFormatter.formatWithCode(
                      converted,
                      widget.listCurrency,
                    ),
                  ),
                Text(_dateLabel(context, before.date)),
                if (before.effectiveImageUrls.isNotEmpty)
                  Icon(
                    Icons.attach_file,
                    size: 16,
                    color: color.onSurfaceVariant,
                  ),
              ],
            ),
            if (stale)
              Text(
                'bulk_expense_unavailable'.tr(),
                style: TextStyle(color: color.error),
              ),
            for (final (label, old, next) in updates)
              _ExpenseFieldChange(label: label.tr(), previous: old, next: next),
          ],
        ),
      ),
    );
  }
}

Widget _cancelBatch(BuildContext context) => TextButton(
  key: const ValueKey('bulk_expense_cancel'),
  onPressed: () => Navigator.of(context).pop(),
  child: Text('cancel'.tr()),
);

class _ExpenseFieldChange extends StatelessWidget {
  const _ExpenseFieldChange({
    required this.label,
    required this.previous,
    required this.next,
  });

  final String label, previous, next;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget value(String caption, String text, {required bool changed}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              caption,
              style: theme.textTheme.labelSmall?.copyWith(
                color: changed ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
            UserText(
              text.isEmpty ? 'bulk_expense_not_set'.tr() : text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: changed ? colors.onSurface : colors.onSurfaceVariant,
                fontWeight: changed ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        );
    final before = value('bulk_expense_before'.tr(), previous, changed: false);
    final after = value('bulk_expense_after'.tr(), next, changed: true);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, constraints) =>
                constraints.maxWidth >=
                    MediaQuery.textScalerOf(context).scale(232)
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: before),
                      const SizedBox(width: 12),
                      Expanded(child: after),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [before, const SizedBox(height: 4), after],
                  ),
          ),
        ],
      ),
    );
  }
}

class ExpenseBatchToolbar extends StatelessWidget {
  const ExpenseBatchToolbar({
    super.key,
    required this.selected,
    required this.matching,
    required this.allMatchingSelected,
    required this.filtered,
    required this.onSelectMatching,
    required this.onClose,
    required this.onEdit,
    required this.onDelete,
  });

  final int selected, matching;
  final bool allMatchingSelected, filtered;
  final VoidCallback onSelectMatching, onClose, onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = 'bulk_expense_selected'.tr(args: [selected.toString()]);
    final selectMatching =
        (filtered ? 'bulk_expense_select_matches' : 'bulk_expense_select_all')
            .tr(args: [matching.toString()]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Material(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: kMinInteractiveDimension,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: count,
                    liveRegion: true,
                    excludeSemantics: true,
                    child: Tooltip(
                      message: count,
                      child: Text(
                        count,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.onSecondaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('bulk_expense_select_all'),
                  tooltip: selectMatching,
                  onPressed: matching == 0 || allMatchingSelected
                      ? null
                      : onSelectMatching,
                  icon: const Icon(Icons.select_all),
                ),
                IconButton.filledTonal(
                  key: const ValueKey('bulk_expense_edit'),
                  tooltip: 'edit'.tr(),
                  onPressed: selected == 0 ? null : onEdit,
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  key: const ValueKey('bulk_expense_delete'),
                  tooltip: 'delete'.tr(),
                  style: IconButton.styleFrom(foregroundColor: colors.error),
                  onPressed: selected == 0 ? null : onDelete,
                  icon: const Icon(Icons.delete_outline),
                ),
                IconButton(
                  tooltip: 'clear'.tr(),
                  icon: const Icon(Icons.close),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
