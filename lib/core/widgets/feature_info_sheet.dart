import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

import '../layout/responsive_sheet.dart';

/// One beat of a [showFeatureInfoSheet] explainer.
class FeatureInfoStep {
  const FeatureInfoStep({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}

/// Explainer sheet: glyph rows that span the sheet width.
///
/// Pass [primaryLabel] only when the footer commits an action. Closing is
/// barrier tap or drag — no Got it / Done / Cancel.
///
/// Unlike [showInfoSheet], the copy is not wrapped in a second bordered
/// panel, so short-form "how X works" content uses the whole sheet instead
/// of leaving dead margins on both sides.
Future<void> showFeatureInfoSheet(
  BuildContext context, {
  required String title,
  required List<FeatureInfoStep> steps,
  String? primaryLabel,
  String? lead,
  Future<void> Function()? onPrimary,
}) {
  return showResponsiveSheet<void>(
    context: context,
    title: title,
    maxHeight: MediaQuery.sizeOf(context).height * 0.85,
    child: Builder(
      builder: (ctx) => FeatureInfoBody(
        steps: steps,
        lead: lead,
        primaryLabel: primaryLabel,
        onPrimary: primaryLabel == null
            ? null
            : () async {
                if (onPrimary != null) await onPrimary();
                if (ctx.mounted) Navigator.pop(ctx);
              },
      ),
    ),
  );
}

/// Body used by [showFeatureInfoSheet].
class FeatureInfoBody extends StatelessWidget {
  const FeatureInfoBody({
    super.key,
    required this.steps,
    this.primaryLabel,
    this.onPrimary,
    this.lead,
  });

  final List<FeatureInfoStep> steps;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? lead;

  /// Glyph box metrics, public so hosts that build their own row lists keep
  /// the same divider indent.
  static const double glyphSize = 40;
  static const double glyphGap = 14;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (lead != null && lead!.isNotEmpty) ...[
            SafaehUserText(
              lead!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
          ],
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) const FeatureInfoRowDivider(),
            FeatureInfoRow(step: steps[i]),
          ],
          if (primaryLabel != null &&
              primaryLabel!.isNotEmpty &&
              onPrimary != null) ...[
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('feature_info_primary'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: onPrimary,
              child: Text(primaryLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// Separator between two [FeatureInfoRow]s, indented past the glyph column.
class FeatureInfoRowDivider extends StatelessWidget {
  const FeatureInfoRowDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: FeatureInfoBody.glyphSize + FeatureInfoBody.glyphGap,
      ),
      child: Divider(
        height: 24,
        color: Theme.of(context).colorScheme.outlineVariant
            .withValues(alpha: 0.45),
      ),
    );
  }
}

/// Glyph + title + description row, optionally followed by [footer].
class FeatureInfoRow extends StatelessWidget {
  const FeatureInfoRow({super.key, required this.step, this.footer});

  final FeatureInfoStep step;

  /// Extra content under the description, e.g. a usage meter.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SafaehGlyphAvatar(
          icon: step.icon,
          radius: FeatureInfoBody.glyphSize / 2,
          square: true,
          backgroundColor: cs.primaryContainer,
          foregroundColor: cs.onPrimaryContainer,
        ),
        const SizedBox(width: FeatureInfoBody.glyphGap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Glyph is 40px; title x-height sits on its vertical centre.
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: SafaehUserText(
                  step.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              SafaehUserText(
                step.description,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              if (footer != null) ...[const SizedBox(height: 10), footer!],
            ],
          ),
        ),
      ],
    );
  }
}
