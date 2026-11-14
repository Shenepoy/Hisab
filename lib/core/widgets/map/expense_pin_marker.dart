import 'package:material_ui/material_ui.dart';

/// Primary-colored map pin used on previews, the picker, and the group map.
class ExpensePinMarker extends StatelessWidget {
  final bool selected;
  final IconData icon;

  const ExpensePinMarker({
    super.key,
    this.selected = false,
    this.icon = Icons.place,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final size = selected ? 40.0 : 32.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colorScheme.primary,
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.28),
            blurRadius: selected ? 10 : 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Icon(
          icon,
          color: colorScheme.onPrimary,
          size: selected ? 22 : 18,
        ),
      ),
    );
  }
}
