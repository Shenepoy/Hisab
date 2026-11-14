import 'package:hisab_cloud/hisab_cloud.dart';

import '../../build_env.dart';
import 'hisab_map_config.dart';

/// Opt the production cloud app into the hosted map-tiles proxy.
///
/// Foss and test keep public OSM tiles. Local/emulator loopback URLs also
/// stay on OSM so a missing local function does not blank maps.
void maybeActivateHisabCloudMap({String? version}) {
  if (hisabDistribution != HisabDistribution.cloud) return;
  if (!isConfigured) return;
  if (!_isHostedBackendUrl(effectiveSupabaseUrl)) return;

  final base = effectiveSupabaseUrl.replaceAll(RegExp(r'/+$'), '');
  HisabMapConfig.activate(
    tileUrlTemplate: '$base/functions/v1/map-tiles?kind=tile&z={z}&x={x}&y={y}',
    staticMapUrlTemplate:
        '$base/functions/v1/map-tiles?kind=static&lat={lat}&lon={lon}&zoom={zoom}&w={w}&h={h}',
    requestHeaders: {
      'apikey': supabaseAnonKey,
      'Authorization': 'Bearer $supabaseAnonKey',
    },
    extraAttributions: const [
      HisabMapAttributionLink(
        label: 'Powered by Geoapify',
        url: 'https://www.geoapify.com/',
      ),
    ],
    version: version,
  );
}

bool _isHostedBackendUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return false;
  return switch (uri.host) {
    'localhost' || '127.0.0.1' || '10.0.2.2' || '::1' => false,
    _ => true,
  };
}
