import 'package:safaeh/safaeh.dart';

/// Bordered ink row for sheet action and picker lists.
class SheetOptionTile extends SafaehLabeledOptionTile {
  const SheetOptionTile({
    super.key,
    required super.title,
    super.subtitle,
    super.leading,
    super.trailing,
    super.onTap,
    super.selected,
    super.destructive,
    super.enabled,
  });
}

/// Vertical list of [SheetOptionTile]s with consistent gaps.
class SheetOptionList extends SafaehOptionList {
  const SheetOptionList({
    super.key,
    required super.children,
    super.padding,
    super.spacing,
  });
}
