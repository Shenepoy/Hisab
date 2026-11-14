import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/debug/dev_mcp/dev_mcp_config.dart';

void main() {
  group('shouldStartDevMcp', () {
    test('starts only for native debug app processes', () {
      expect(
        shouldStartDevMcp(
          debugMode: true,
          isWeb: false,
          flutterTest: false,
          integrationTest: false,
        ),
        isTrue,
      );
    });

    test('never starts in release or production cloud', () {
      expect(
        shouldStartDevMcp(
          debugMode: false,
          isWeb: false,
          flutterTest: false,
          integrationTest: false,
        ),
        isFalse,
      );
    });

    test('never starts on web', () {
      expect(
        shouldStartDevMcp(
          debugMode: true,
          isWeb: true,
          flutterTest: false,
          integrationTest: false,
        ),
        isFalse,
      );
    });

    test('never starts under Flutter or integration tests', () {
      expect(
        shouldStartDevMcp(
          debugMode: true,
          isWeb: false,
          flutterTest: true,
          integrationTest: false,
        ),
        isFalse,
      );
      expect(
        shouldStartDevMcp(
          debugMode: true,
          isWeb: false,
          flutterTest: false,
          integrationTest: true,
        ),
        isFalse,
      );
    });
  });
}
