import 'package:material_ui/material_ui.dart';
import 'package:safaeh/safaeh.dart';

/// Compatibility alias for [SafaehContentAlignedPage].
class ContentAlignedPage extends SafaehContentAlignedPage {
  const ContentAlignedPage({super.key, required super.builder});
}

/// Compatibility wrapper over [SafaehContentAlignedAppBar.forContentArea].
class ContentAlignedAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const ContentAlignedAppBar({
    super.key,
    required this.contentAreaWidth,
    this.leading,
    this.leadingWidth,
    required this.title,
    this.actions,
    this.centerTitle = true,
  });

  final double contentAreaWidth;
  final Widget? leading;
  final double? leadingWidth;
  final Widget title;
  final List<Widget>? actions;
  final bool centerTitle;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return SafaehContentAlignedAppBar.forContentArea(
      context,
      contentAreaWidth: contentAreaWidth,
      leading: leading,
      leadingWidth: leadingWidth,
      title: title,
      actions: actions,
      centerTitle: centerTitle,
    );
  }
}
