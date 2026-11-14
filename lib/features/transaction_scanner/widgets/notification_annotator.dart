import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/user_text.dart';
import '../../../core/widgets/sheet_helpers.dart';
import '../domain/field_span.dart';
import '../domain/transaction_intent.dart';
import '../services/parser/merchant_extractor.dart';
import '../services/transaction_parser.dart';
import '../utils/annotation_tokens.dart';
import 'transaction_intent_icon.dart';

Color fieldRoleColor(FieldRole role, ColorScheme cs) {
  switch (role) {
    case FieldRole.amount:
      return const Color(0xFF2EAD5B);
    case FieldRole.currency:
      return const Color(0xFF0D9488);
    case FieldRole.merchant:
      return const Color(0xFFEA580C);
    case FieldRole.place:
      return const Color(0xFF2563EB);
    case FieldRole.date:
      return const Color(0xFF7C3AED);
    case FieldRole.card:
      return const Color(0xFF64748B);
    case FieldRole.ignore:
      return cs.outline;
  }
}

String fieldRoleLabelKey(FieldRole role) {
  switch (role) {
    case FieldRole.amount:
      return 'scanner_role_amount';
    case FieldRole.currency:
      return 'scanner_role_currency';
    case FieldRole.merchant:
      return 'scanner_role_merchant';
    case FieldRole.place:
      return 'scanner_role_place';
    case FieldRole.date:
      return 'scanner_role_date';
    case FieldRole.card:
      return 'scanner_role_card';
    case FieldRole.ignore:
      return 'scanner_role_ignore';
  }
}

/// Tappable notification body with color-coded field spans.
class NotificationAnnotator extends StatelessWidget {
  final String title;
  final String body;
  final List<FieldSpan> spans;
  final ValueChanged<List<FieldSpan>> onSpansChanged;
  final ValueChanged<String>? onTokenTapped;
  final ScannerTransactionIntent? selectedIntent;
  final bool compact;

  const NotificationAnnotator({
    super.key,
    required this.title,
    required this.body,
    required this.spans,
    required this.onSpansChanged,
    this.onTokenTapped,
    this.selectedIntent,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    if (compact) {
      return Card(
        child: Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            leading: Icon(Icons.notifications_outlined, color: cs.primary),
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              'scanner_raw_notification'.tr(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            children: [
              _AnnotatedBody(
                body: body,
                spans: spans,
                onTapToken: (selectionContext, start, end, onRangeChanged) {
                  if (onTokenTapped != null &&
                      start >= 0 &&
                      end <= body.length &&
                      end > start) {
                    onTokenTapped!(body.substring(start, end));
                  }
                  return _pickRole(
                    context,
                    selectionContext,
                    start,
                    end,
                    onRangeChanged: onRangeChanged,
                  );
                },
              ),
              if (selectedIntent != null) ...[
                const SizedBox(height: 10),
                _SelectedIntentPreview(intent: selectedIntent!),
              ],
              const SizedBox(height: 10),
              _roleLegend(context),
            ],
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.notifications_outlined, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _AnnotatedBody(
              body: body,
              spans: spans,
              onTapToken: (selectionContext, start, end, onRangeChanged) {
                if (onTokenTapped != null &&
                    start >= 0 &&
                    end <= body.length &&
                    end > start) {
                  onTokenTapped!(body.substring(start, end));
                }
                return _pickRole(
                  context,
                  selectionContext,
                  start,
                  end,
                  onRangeChanged: onRangeChanged,
                );
              },
            ),
            if (selectedIntent != null) ...[
              const SizedBox(height: 10),
              _SelectedIntentPreview(intent: selectedIntent!),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: FieldRole.values
                  .where((r) => r != FieldRole.ignore)
                  .map((role) {
                    return Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: CircleAvatar(
                        backgroundColor: fieldRoleColor(role, cs),
                        radius: 6,
                      ),
                      label: Text(fieldRoleLabelKey(role).tr()),
                    );
                  })
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roleLegend(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: FieldRole.values.where((r) => r != FieldRole.ignore).map((
        role,
      ) {
        return Chip(
          visualDensity: VisualDensity.compact,
          avatar: CircleAvatar(
            backgroundColor: fieldRoleColor(role, cs),
            radius: 6,
          ),
          label: Text(fieldRoleLabelKey(role).tr()),
        );
      }).toList(),
    );
  }

  Future<void> _pickRole(
    BuildContext context,
    BuildContext selectionContext,
    int start,
    int end, {
    required void Function(int start, int end) onRangeChanged,
  }) async {
    await Scrollable.ensureVisible(
      selectionContext,
      alignment: 0.08,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    if (!context.mounted || !selectionContext.mounted) return;
    final range = _MutableRange(start: start, end: end);
    final existing = spans
        .where((s) => s.start < range.end && s.end > range.start)
        .firstOrNull;
    final role = await showOptionPickerSheet<FieldRole>(
      context,
      title: 'scanner_assign_field'.tr(),
      header: _SelectedTokenPreview(
        body: body,
        range: range,
        onRangeChanged: onRangeChanged,
      ),
      selected: existing?.role,
      options: [
        for (final role in FieldRole.values)
          SheetPickerOption<FieldRole>(
            value: role,
            label: fieldRoleLabelKey(role).tr(),
            leading: CircleAvatar(
              backgroundColor: fieldRoleColor(
                role,
                Theme.of(context).colorScheme,
              ),
              radius: 8,
            ),
          ),
      ],
    );
    if (role == null) return;
    final next = [
      ...spans.where((s) => !(s.start < range.end && s.end > range.start)),
      if (role != FieldRole.ignore)
        FieldSpan(role: role, start: range.start, end: range.end),
    ];
    onSpansChanged(next);
  }
}

class _MutableRange {
  int start;
  int end;

  _MutableRange({required this.start, required this.end});
}

class _SelectedTokenPreview extends StatefulWidget {
  final String body;
  final _MutableRange range;
  final void Function(int start, int end) onRangeChanged;

  const _SelectedTokenPreview({
    required this.body,
    required this.range,
    required this.onRangeChanged,
  });

  @override
  State<_SelectedTokenPreview> createState() => _SelectedTokenPreviewState();
}

class _SelectedTokenPreviewState extends State<_SelectedTokenPreview> {
  void _nudge({int startDelta = 0, int endDelta = 0}) {
    final next = nudgeAnnotationRange(
      widget.body,
      start: widget.range.start,
      end: widget.range.end,
      startDelta: startDelta,
      endDelta: endDelta,
    );
    if (next.start == widget.range.start && next.end == widget.range.end) {
      return;
    }
    setState(() {
      widget.range.start = next.start;
      widget.range.end = next.end;
    });
    widget.onRangeChanged(next.start, next.end);
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.body
        .substring(widget.range.start, widget.range.end)
        .trim();
    final direction =
        resolveUserTextDirection(text) ?? Directionality.of(context);
    final canGrowStart = widget.range.start > 0;
    final canShrinkStart = widget.range.start < widget.range.end - 1;
    final canShrinkEnd = widget.range.end > widget.range.start + 1;
    final canGrowEnd = widget.range.end < widget.body.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              IconButton(
                key: const Key('scanner_tune_start_out'),
                tooltip: 'scanner_tune_start_out'.tr(),
                visualDensity: VisualDensity.compact,
                onPressed: canGrowStart ? () => _nudge(startDelta: -1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                key: const Key('scanner_tune_start_in'),
                tooltip: 'scanner_tune_start_in'.tr(),
                visualDensity: VisualDensity.compact,
                onPressed: canShrinkStart ? () => _nudge(startDelta: 1) : null,
                icon: const Icon(Icons.chevron_right),
              ),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.center,
                  child: Chip(
                    avatar: const Icon(Icons.text_fields_outlined, size: 18),
                    label: Directionality(
                      textDirection: direction,
                      child: Text(
                        key: const Key('scanner_selected_token_preview'),
                        text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
              IconButton(
                key: const Key('scanner_tune_end_in'),
                tooltip: 'scanner_tune_end_in'.tr(),
                visualDensity: VisualDensity.compact,
                onPressed: canShrinkEnd ? () => _nudge(endDelta: -1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                key: const Key('scanner_tune_end_out'),
                tooltip: 'scanner_tune_end_out'.tr(),
                visualDensity: VisualDensity.compact,
                onPressed: canGrowEnd ? () => _nudge(endDelta: 1) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'scanner_tune_hint'.tr(),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _SelectedIntentPreview extends StatelessWidget {
  final ScannerTransactionIntent intent;

  const _SelectedIntentPreview({required this.intent});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Chip(
      key: const Key('scanner_selected_intent_preview'),
      avatar: Icon(
        transactionIntentIcon(intent),
        size: 18,
        color: colorScheme.onPrimaryContainer,
      ),
      label: Text(
        '${'scanner_transaction_intent'.tr()}: ${intent.labelKey.tr()}',
      ),
      backgroundColor: colorScheme.primaryContainer,
      side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.7)),
      labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: colorScheme.onPrimaryContainer,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _AnnotatedBody extends StatefulWidget {
  final String body;
  final List<FieldSpan> spans;
  final Future<void> Function(
    BuildContext selectionContext,
    int start,
    int end,
    void Function(int start, int end) onRangeChanged,
  )
  onTapToken;

  const _AnnotatedBody({
    required this.body,
    required this.spans,
    required this.onTapToken,
  });

  @override
  State<_AnnotatedBody> createState() => _AnnotatedBodyState();
}

class _AnnotatedBodyState extends State<_AnnotatedBody> {
  int? _rangeAnchor;
  int? _activeStart;
  int? _activeEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bodyDirection =
        resolveUserTextDirection(widget.body) ?? Directionality.of(context);
    final tokens = tokenizeAnnotationBody(widget.body);
    final tokenWidgets = <Widget>[];
    for (var index = 0; index < tokens.length; index++) {
      final token = tokens[index];
      final covering = widget.spans
          .where((s) => s.start < token.end && s.end > token.start)
          .firstOrNull;
      final tokenText = widget.body.substring(token.start, token.end);
      final tokenDirection =
          resolveUserTextDirection(tokenText) ?? TextDirection.ltr;
      final rangeSelected =
          _rangeAnchor == index ||
          (_activeStart != null &&
              _activeEnd != null &&
              _activeStart! < token.end &&
              _activeEnd! > token.start);
      tokenWidgets.add(
        GestureDetector(
          onTap: () async {
            final anchor = _rangeAnchor;
            if (anchor == null) {
              setState(() {
                _activeStart = token.start;
                _activeEnd = token.end;
              });
              try {
                await widget.onTapToken(context, token.start, token.end, (
                  start,
                  end,
                ) {
                  if (!mounted) return;
                  setState(() {
                    _activeStart = start;
                    _activeEnd = end;
                  });
                });
              } finally {
                if (mounted) {
                  setState(() {
                    _rangeAnchor = null;
                    _activeStart = null;
                    _activeEnd = null;
                  });
                }
              }
              return;
            }
            final first = anchor < index ? anchor : index;
            final last = anchor < index ? index : anchor;
            final start = tokens[first].start;
            final end = tokens[last].end;
            setState(() {
              _rangeAnchor = null;
              _activeStart = start;
              _activeEnd = end;
            });
            try {
              await widget.onTapToken(context, start, end, (
                nextStart,
                nextEnd,
              ) {
                if (!mounted) return;
                setState(() {
                  _activeStart = nextStart;
                  _activeEnd = nextEnd;
                });
              });
            } finally {
              if (mounted) {
                setState(() {
                  _rangeAnchor = null;
                  _activeStart = null;
                  _activeEnd = null;
                });
              }
            }
          },
          onLongPress: () => setState(() {
            _rangeAnchor = index;
            _activeStart = token.start;
            _activeEnd = token.end;
          }),
          child: Container(
            key: ValueKey('annotated_token_${token.start}_${token.end}'),
            margin: const EdgeInsets.symmetric(vertical: 1),
            padding: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: rangeSelected
                  ? cs.primary.withValues(alpha: 0.22)
                  : covering == null
                  ? null
                  : fieldRoleColor(covering.role, cs).withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(4),
              border: rangeSelected
                  ? Border.all(color: cs.primary.withValues(alpha: 0.7))
                  : null,
            ),
            child: Directionality(
              textDirection: tokenDirection,
              child: Text(
                tokenText,
                textDirection: tokenDirection,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Directionality(
          textDirection: bodyDirection,
          child: Wrap(
            key: const Key('annotated_notification_body'),
            alignment: WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            textDirection: bodyDirection,
            children: tokenWidgets,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _rangeAnchor == null
              ? 'scanner_multiword_hint'.tr()
              : 'scanner_range_selection_active'.tr(),
          style: theme.textTheme.bodySmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Apply labeled spans back onto extracted field values.
({
  int? amountCents,
  String? currency,
  String? merchant,
  String? place,
  String? card,
})
valuesFromSpans(String body, List<FieldSpan> spans) {
  String? textFor(FieldRole role) {
    final span = spans.where((s) => s.role == role).firstOrNull;
    if (span == null) return null;
    if (span.start < 0 || span.end > body.length || span.end <= span.start) {
      return null;
    }
    return body.substring(span.start, span.end).trim();
  }

  final amountRaw = textFor(FieldRole.amount);
  final currencyRaw = textFor(FieldRole.currency);
  return (
    amountCents: amountRaw == null
        ? null
        : TransactionParser.parseAmountToCents(amountRaw),
    currency: currencyRaw == null
        ? null
        : TransactionParser.extractCurrencyCode(currencyRaw) ??
              (RegExp(r'^[A-Za-z]{3}$').hasMatch(currencyRaw)
                  ? currencyRaw.toUpperCase()
                  : currencyRaw),
    merchant: MerchantExtractor.cleanMerchant(textFor(FieldRole.merchant)),
    place: textFor(FieldRole.place),
    card: textFor(FieldRole.card),
  );
}
