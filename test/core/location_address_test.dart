import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/services/location_service.dart';

void main() {
  group('joinAddressParts', () {
    test('joins unique non-empty parts', () {
      expect(
        joinAddressParts(['King Fahd Rd', 'Riyadh', 'Saudi Arabia']),
        'King Fahd Rd, Riyadh, Saudi Arabia',
      );
    });

    test('drops blanks and consecutive duplicates', () {
      expect(
        joinAddressParts(['Riyadh', '', 'Riyadh', ' Saudi Arabia ']),
        'Riyadh, Saudi Arabia',
      );
    });

    test('returns null when empty', () {
      expect(joinAddressParts([null, '  ', '']), isNull);
    });
  });

  group('parseGpsCoordinates', () {
    test('parses comma-separated coordinates', () {
      expect(parseGpsCoordinates('24.7136, 46.6753'), (
        latitude: 24.7136,
        longitude: 46.6753,
      ));
    });

    test('parses geo and gps prefixes', () {
      expect(parseGpsCoordinates('geo:-33.8688,151.2093'), (
        latitude: -33.8688,
        longitude: 151.2093,
      ));
      expect(parseGpsCoordinates('GPS: 51.5072  -0.1276'), (
        latitude: 51.5072,
        longitude: -0.1276,
      ));
    });

    test('rejects invalid coordinate ranges and addresses', () {
      expect(parseGpsCoordinates('91, 0'), isNull);
      expect(parseGpsCoordinates('24.7, 181'), isNull);
      expect(parseGpsCoordinates('King Fahd Road, Riyadh'), isNull);
    });
  });
}
