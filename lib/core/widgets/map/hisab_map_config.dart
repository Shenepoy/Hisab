const kHisabOsmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const kHisabMapSite = 'https://hisab.shenepoy.com';
const kHisabOsmAttributionUrl = 'https://www.openstreetmap.org/copyright';
const kHisabMapCacheMaxBytes = 50 * 1000 * 1000;
const kHisabMapCacheFreshAge = Duration(days: 7);

/// HTTP User-Agent for OSM public tiles and outbound map requests.
String hisabMapUserAgent(String version) => 'Hisab/$version (+$kHisabMapSite)';

/// Extra attribution chip shown next to OpenStreetMap.
class HisabMapAttributionLink {
  final String label;
  final String url;

  const HisabMapAttributionLink({required this.label, required this.url});
}

/// Runtime map tile/preview configuration.
///
/// Defaults to public OSM tiles. Hosted production cloud may [activate] a
/// proxied template; foss and test leave this unset.
class HisabMapConfig {
  HisabMapConfig._({
    required this.tileUrlTemplate,
    required this.userAgent,
    this.requestHeaders = const {},
    this.staticMapUrlTemplate,
    this.extraAttributions = const [],
  });

  static HisabMapConfig _current = HisabMapConfig.osm();

  static HisabMapConfig get current => _current;

  final String tileUrlTemplate;
  final String userAgent;
  final Map<String, String> requestHeaders;
  final String? staticMapUrlTemplate;
  final List<HisabMapAttributionLink> extraAttributions;

  bool get usesStaticPreview {
    final template = staticMapUrlTemplate;
    return template != null && template.isNotEmpty;
  }

  factory HisabMapConfig.osm({String version = 'dev'}) {
    return HisabMapConfig._(
      tileUrlTemplate: kHisabOsmTileUrl,
      userAgent: hisabMapUserAgent(version),
    );
  }

  /// Apply the app version to the current config's User-Agent.
  static void setVersion(String version) {
    final current = _current;
    _current = HisabMapConfig._(
      tileUrlTemplate: current.tileUrlTemplate,
      userAgent: hisabMapUserAgent(version),
      requestHeaders: current.requestHeaders,
      staticMapUrlTemplate: current.staticMapUrlTemplate,
      extraAttributions: current.extraAttributions,
    );
  }

  /// Switch live tiles (and optional static previews) to a hosted proxy.
  static void activate({
    required String tileUrlTemplate,
    required Map<String, String> requestHeaders,
    String? staticMapUrlTemplate,
    List<HisabMapAttributionLink> extraAttributions = const [],
    String? version,
  }) {
    final resolvedVersion =
        version ?? _versionFromUserAgent(_current.userAgent);
    _current = HisabMapConfig._(
      tileUrlTemplate: tileUrlTemplate,
      userAgent: hisabMapUserAgent(resolvedVersion),
      requestHeaders: Map<String, String>.unmodifiable(requestHeaders),
      staticMapUrlTemplate: staticMapUrlTemplate,
      extraAttributions: extraAttributions,
    );
  }

  static void reset() {
    _current = HisabMapConfig.osm();
  }

  String staticMapUrl({
    required double latitude,
    required double longitude,
    required int zoom,
    required int width,
    required int height,
  }) {
    final template = staticMapUrlTemplate;
    if (template == null || template.isEmpty) {
      throw StateError('staticMapUrlTemplate is not configured');
    }
    return template
        .replaceAll('{lat}', latitude.toString())
        .replaceAll('{lon}', longitude.toString())
        .replaceAll('{zoom}', zoom.toString())
        .replaceAll('{w}', width.toString())
        .replaceAll('{h}', height.toString());
  }

  static String _versionFromUserAgent(String userAgent) {
    final match = RegExp(r'^Hisab/(\S+)').firstMatch(userAgent);
    return match?.group(1) ?? 'dev';
  }
}
