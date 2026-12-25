import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/blood_orange_theme.dart';

class PersonalBalanceLabel extends StatelessWidget {
  const PersonalBalanceLabel({
    super.key,
    required this.cents,
    required this.hasOpenPayments,
    this.style,
  });

  final int cents;
  final bool hasOpenPayments;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (cents) {
      > 0 => (Icons.south_west_rounded, 'you_are_owed'),
      < 0 => (Icons.north_east_rounded, 'you_owe'),
      _ when hasOpenPayments => (
        Icons.swap_vert_rounded,
        'balance_zero_net_open',
      ),
      _ => (Icons.check_circle_outline_rounded, 'balance_personal_settled'),
    };
    final color = BalanceColors.of(Theme.of(context)).personalNet(cents);
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Icon(icon, size: 18, color: color),
        Text(
          label.tr(),
          style: style?.copyWith(color: color) ?? TextStyle(color: color),
        ),
      ],
    );
  }
}
