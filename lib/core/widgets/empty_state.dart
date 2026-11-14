import 'package:safaeh/safaeh.dart';

/// Compatibility alias for leftover public FOSS imports.
class EmptyState extends SafaehEmptyState {
  const EmptyState({
    super.key,
    required super.icon,
    required super.title,
    super.subtitle,
    super.actionLabel,
    super.onAction,
    super.actionIcon,
    super.iconSize,
  });
}
