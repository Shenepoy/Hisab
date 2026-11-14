import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

/// One row in an [AnchoredDropdownChip] menu.
class AnchoredDropdownOption<T> {
  const AnchoredDropdownOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Tag-styled chip that opens an anchored menu under the button (not a sheet).
class AnchoredDropdownChip<T> extends StatefulWidget {
  const AnchoredDropdownChip({
    super.key,
    required this.icon,
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.active = false,
    this.expand = false,
  });

  final IconData icon;
  final String label;
  final List<AnchoredDropdownOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;

  /// When true, chip uses the emphasized (selected-filter) look.
  final bool active;

  /// When true, fills the parent width and ellipsizes the label (for dense rows).
  final bool expand;

  @override
  State<AnchoredDropdownChip<T>> createState() =>
      _AnchoredDropdownChipState<T>();
}

class _AnchoredDropdownChipState<T> extends State<AnchoredDropdownChip<T>> {
  final _anchorKey = GlobalKey();
  double? _anchorWidth;

  @override
  void initState() {
    super.initState();
    _scheduleAnchorMeasurement();
  }

  @override
  void didUpdateWidget(covariant AnchoredDropdownChip<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label != widget.label ||
        oldWidget.expand != widget.expand ||
        oldWidget.active != widget.active ||
        oldWidget.icon != widget.icon) {
      _scheduleAnchorMeasurement();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleAnchorMeasurement();
  }

  void _scheduleAnchorMeasurement() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final renderObject = _anchorKey.currentContext?.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) return;
      final width = renderObject.size.width;
      if (width > 0 && width != _anchorWidth) {
        setState(() => _anchorWidth = width);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final subtle = context.safaehSubtleAccents;
    final menuMaxWidth = math.max(280.0, _anchorWidth ?? 0.0);

    return MenuAnchor(
      // Let the tap reach another chip so it can open in the same gesture.
      consumeOutsideTap: false,
      crossAxisUnconstrained: false,
      style: MenuStyle(
        minimumSize: _anchorWidth == null
            ? null
            : WidgetStatePropertyAll(Size(_anchorWidth!, 0)),
        backgroundColor: WidgetStatePropertyAll(cs.surfaceContainerHigh),
        elevation: const WidgetStatePropertyAll(8),
        shadowColor: WidgetStatePropertyAll(cs.shadow.withValues(alpha: 0.28)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        ),
        maximumSize: WidgetStatePropertyAll(
          Size(menuMaxWidth, MediaQuery.sizeOf(context).height * 0.45),
        ),
      ),
      alignmentOffset: const Offset(0, 8),
      builder: (context, controller, _) {
        final bg = widget.active
            ? cs.primaryContainer
            : cs.surfaceContainerHighest.withValues(alpha: 0.65);
        final fg = widget.active ? cs.onPrimaryContainer : cs.onSurface;
        final iconColor = widget.active
            ? cs.onPrimaryContainer
            : cs.onSurfaceVariant;
        final labelStyle = theme.textTheme.labelLarge?.copyWith(
          color: fg,
          fontWeight: widget.active ? FontWeight.w700 : FontWeight.w500,
        );
        final labelText = SafaehUserText(
          widget.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: labelStyle,
        );

        return Material(
          color: bg,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () {
              if (controller.isOpen) {
                controller.close();
              } else {
                controller.open();
              }
            },
            child: Container(
              key: _anchorKey,
              width: widget.expand ? double.infinity : null,
              padding: EdgeInsetsDirectional.only(
                start: widget.expand ? 10 : 14,
                end: widget.expand ? 6 : 10,
                top: 10,
                bottom: 10,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: widget.active
                      ? cs.primary.withValues(alpha: 0.35)
                      : cs.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: widget.expand
                    ? MainAxisSize.max
                    : MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 18, color: iconColor),
                  SizedBox(width: widget.expand ? 6 : 8),
                  if (widget.expand)
                    Expanded(child: labelText)
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 112),
                      child: labelText,
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    controller.isOpen
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: iconColor,
                  ),
                ],
              ),
            ),
          ),
        );
      },
      menuChildren: [
        for (var i = 0; i < widget.options.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          MenuItemButton(
            leadingIcon: widget.options[i].icon == null
                ? null
                : Icon(
                    widget.options[i].icon,
                    size: 20,
                    color: widget.options[i].value == widget.selected
                        ? cs.primary
                        : cs.onSurfaceVariant,
                  ),
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (widget.options[i].value == widget.selected) {
                  return SafaehAccentSurfaces.emphasizedFill(
                    cs,
                    subtle: subtle,
                  );
                }
                return cs.surfaceContainerLow;
              }),
              side: WidgetStateProperty.resolveWith((states) {
                final selectedRow = widget.options[i].value == widget.selected;
                return BorderSide(
                  color: selectedRow
                      ? SafaehAccentSurfaces.emphasizedBorder(
                          cs,
                          subtle: subtle,
                        )
                      : cs.outlineVariant.withValues(alpha: 0.45),
                );
              }),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
            ),
            onPressed: () => widget.onSelected(widget.options[i].value),
            child: SafaehUserText(
              widget.options[i].label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: widget.options[i].value == widget.selected
                    ? FontWeight.w700
                    : FontWeight.w600,
                color: widget.options[i].value == widget.selected
                    ? cs.onPrimaryContainer
                    : cs.onSurface,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}
