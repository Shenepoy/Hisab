import 'package:safaeh/safaeh.dart';

/// Compatibility alias for leftover public FOSS imports.
class KpiCard extends SafaehKpiCard {
  const KpiCard({
    super.key,
    required super.label,
    required super.value,
    super.flat,
  });
}
