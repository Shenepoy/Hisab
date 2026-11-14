import 'package:safaeh/safaeh.dart';

/// Compatibility alias for leftover public FOSS imports.
typedef InlineBannerTone = SafaehBannerTone;

/// Compatibility alias for leftover public FOSS imports.
class InlineBanner extends SafaehInlineBanner {
  const InlineBanner({
    super.key,
    required super.message,
    super.detail,
    super.tone,
    super.icon,
    super.actions,
    super.trailing,
    super.fullBleed,
  });
}
