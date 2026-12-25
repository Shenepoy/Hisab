import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

abstract final class BloodOrangeTheme {
  static const id = 'bloodOrange';
  static const lightPrimary = Color(0xFFAC391B);

  static ThemeData build(Brightness brightness, {bool amoled = false}) {
    final dark = brightness == Brightness.dark;
    final canvas = dark
        ? (amoled ? Colors.black : const Color(0xFF191713))
        : const Color(0xFFFAF6EF);
    final panel = dark
        ? (amoled ? const Color(0xFF10100E) : const Color(0xFF24211C))
        : const Color(0xFFFFFDF8);
    final raised = dark
        ? (amoled ? const Color(0xFF1B1B18) : const Color(0xFF302C25))
        : const Color(0xFFF2EBE1);
    final ink = dark ? const Color(0xFFF5EEE4) : const Color(0xFF29251F);
    final muted = dark ? const Color(0xFFC8BFB2) : const Color(0xFF615A50);
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFD64C24),
      brightness: brightness,
      primary: dark ? const Color(0xFFFFAB8A) : lightPrimary,
      onPrimary: dark ? const Color(0xFF471808) : Colors.white,
      primaryContainer: dark
          ? const Color(0xFF64301E)
          : const Color(0xFFFFDBCE),
      onPrimaryContainer: dark
          ? const Color(0xFFFFDDCF)
          : const Color(0xFF4B190B),
      secondary: dark ? const Color(0xFFB8CC99) : const Color(0xFF4F6338),
      onSecondary: dark ? const Color(0xFF243516) : Colors.white,
      secondaryContainer: dark
          ? const Color(0xFF354329)
          : const Color(0xFFDFE8CE),
      onSecondaryContainer: dark
          ? const Color(0xFFE1EDCB)
          : const Color(0xFF263517),
      surface: canvas,
      surfaceDim: dark ? canvas : raised,
      surfaceBright: dark ? raised : panel,
      surfaceContainerLowest: dark ? canvas : panel,
      surfaceContainerLow: panel,
      surfaceContainer: panel,
      surfaceContainerHigh: raised,
      surfaceContainerHighest: raised,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: dark ? const Color(0xFF958A7C) : const Color(0xFF807568),
      outlineVariant: dark ? const Color(0xFF494238) : const Color(0xFFE1D7CA),
      error: dark ? const Color(0xFFFFB2BE) : const Color(0xFFA52640),
      onError: dark ? const Color(0xFF501326) : Colors.white,
    );
    final money = BalanceColors(
      incoming: dark ? const Color(0xFF83D8BB) : const Color(0xFF146652),
      outgoing: dark ? const Color(0xFFFF6182) : const Color(0xFFD2004B),
      settled: muted,
      memberAmount: ink,
    );
    final theme = dark
        ? FlexThemeData.dark(
            colorScheme: scheme,
            scaffoldBackground: canvas,
            extensions: [money],
          )
        : FlexThemeData.light(
            colorScheme: scheme,
            scaffoldBackground: canvas,
            extensions: [money],
          );
    return theme.copyWith(
      colorScheme: scheme,
      canvasColor: canvas,
      cardColor: panel,
    );
  }
}

/// Money directions are relative to the viewer. Other members' net totals can
/// include payments between people other than the viewer.
class BalanceColors extends ThemeExtension<BalanceColors> {
  const BalanceColors({
    required this.incoming,
    required this.outgoing,
    required this.settled,
    this.memberAmount,
  });

  final Color incoming;
  final Color outgoing;
  final Color settled;
  final Color? memberAmount;

  static BalanceColors of(ThemeData theme) =>
      theme.extension<BalanceColors>() ??
      BalanceColors(
        incoming: theme.colorScheme.primary,
        outgoing: theme.colorScheme.error,
        settled: theme.colorScheme.primary,
      );

  Color personalNet(int cents) => cents == 0
      ? settled
      : cents > 0
      ? incoming
      : outgoing;

  Color memberNet(int cents) =>
      cents == 0 ? settled : memberAmount ?? personalNet(cents);

  Color? transfer({required String from, required String to, String? viewer}) {
    if (from == viewer) return outgoing;
    if (to == viewer) return incoming;
    return memberAmount;
  }

  @override
  BalanceColors copyWith({
    Color? incoming,
    Color? outgoing,
    Color? settled,
    Color? memberAmount,
  }) => BalanceColors(
    incoming: incoming ?? this.incoming,
    outgoing: outgoing ?? this.outgoing,
    settled: settled ?? this.settled,
    memberAmount: memberAmount ?? this.memberAmount,
  );

  @override
  BalanceColors lerp(BalanceColors? other, double t) {
    if (other == null) return this;
    return BalanceColors(
      incoming: Color.lerp(incoming, other.incoming, t)!,
      outgoing: Color.lerp(outgoing, other.outgoing, t)!,
      settled: Color.lerp(settled, other.settled, t)!,
      memberAmount: Color.lerp(memberAmount, other.memberAmount, t),
    );
  }
}
