import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/widgets/map/hisab_map_config.dart';

void main() {
  tearDown(HisabMapConfig.reset);

  test('defaults to OSM tiles and a contactable User-Agent', () {
    final config = HisabMapConfig.current;
    expect(config.tileUrlTemplate, kHisabOsmTileUrl);
    expect(config.userAgent, 'Hisab/dev (+https://hisab.shenepoy.com)');
    expect(config.usesStaticPreview, isFalse);
    expect(config.extraAttributions, isEmpty);
    expect(config.requestHeaders, isEmpty);
  });

  test('setVersion updates the User-Agent while keeping OSM tiles', () {
    HisabMapConfig.setVersion('0.7.30');
    expect(
      HisabMapConfig.current.userAgent,
      'Hisab/0.7.30 (+https://hisab.shenepoy.com)',
    );
    expect(HisabMapConfig.current.tileUrlTemplate, kHisabOsmTileUrl);
  });

  test('activate switches the tile template and extra attribution', () {
    HisabMapConfig.setVersion('1.2.3');
    HisabMapConfig.activate(
      tileUrlTemplate:
          'https://example.test/map-tiles?kind=tile&z={z}&x={x}&y={y}',
      staticMapUrlTemplate: 'https://example.test/map-tiles?kind=static&lat={lat}&lon={lon}&zoom={zoom}&w={w}&h={h}',
      requestHeaders: const {'apikey': 'anon'},
      extraAttributions: const [
        HisabMapAttributionLink(
          label: 'Powered by tiles',
          url: 'https://example.test/',
        ),
      ],
    );

    final config = HisabMapConfig.current;
    expect(config.tileUrlTemplate, contains('example.test/map-tiles'));
    expect(config.tileUrlTemplate, isNot(kHisabOsmTileUrl));
    expect(config.usesStaticPreview, isTrue);
    expect(config.requestHeaders['apikey'], 'anon');
    expect(config.userAgent, 'Hisab/1.2.3 (+https://hisab.shenepoy.com)');
    expect(config.extraAttributions.single.label, 'Powered by tiles');
    expect(
      config.staticMapUrl(
        latitude: 24.7136,
        longitude: 46.6753,
        zoom: 15,
        width: 600,
        height: 280,
      ),
      'https://example.test/map-tiles?kind=static&lat=24.7136&lon=46.6753&zoom=15&w=600&h=280',
    );
  });
}
