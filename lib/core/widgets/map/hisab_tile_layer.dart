import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

import 'hisab_map_config.dart';

export 'hisab_map_config.dart';

/// Dark-mode invert so raster tiles match the app theme.
const kHisabMapDarkInvert = ColorFilter.matrix(<double>[
  -0.2126,
  -0.7152,
  -0.0722,
  0,
  255,
  -0.2126,
  -0.7152,
  -0.0722,
  0,
  255,
  -0.2126,
  -0.7152,
  -0.0722,
  0,
  255,
  0,
  0,
  0,
  1,
  0,
]);

/// OSM (or proxied) raster tiles with a dark-mode invert.
class HisabTileLayer extends StatelessWidget {
  const HisabTileLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final config = HisabMapConfig.current;
    final tiles = TileLayer(
      urlTemplate: config.tileUrlTemplate,
      userAgentPackageName: 'com.shenepoy.hisab',
      retinaMode: RetinaMode.isHighDensity(context),
      tileProvider: NetworkTileProvider(
        headers: <String, String>{
          'User-Agent': config.userAgent,
          ...config.requestHeaders,
        },
        cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
          maxCacheSize: kHisabMapCacheMaxBytes,
          overrideFreshAge: kHisabMapCacheFreshAge,
        ),
      ),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) return tiles;
    return ColorFiltered(colorFilter: kHisabMapDarkInvert, child: tiles);
  }
}

/// Compact map attribution required by the tile usage policy.
class HisabMapAttribution extends StatelessWidget {
  const HisabMapAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    final extras = HisabMapConfig.current.extraAttributions;
    return RichAttributionWidget(
      alignment: AttributionAlignment.bottomRight,
      showFlutterMapAttribution: false,
      attributions: [
        TextSourceAttribution(
          'OpenStreetMap',
          onTap: () {
            launchUrl(
              Uri.parse(kHisabOsmAttributionUrl),
              mode: LaunchMode.externalApplication,
            );
          },
        ),
        for (final extra in extras)
          TextSourceAttribution(
            extra.label,
            onTap: () {
              launchUrl(
                Uri.parse(extra.url),
                mode: LaunchMode.externalApplication,
              );
            },
          ),
      ],
    );
  }
}
