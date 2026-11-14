import 'package:hisab_backend/hisab_backend.dart';

import 'scanner_ai_service.dart';
import 'scanner_confidence.dart';
import 'transaction_parser.dart';

/// Decides whether a regex parse needs AI help and performs the call.
///
/// Kept behind an interface so the flush pipeline can be tested without
/// touching settings or network.
abstract class ScannerEnricher {
  bool shouldEnrich(ParseResult result);
  Future<ParseResult> enrich(String body, ParseResult result);
}

/// Configuration snapshot read from settings at flush time.
class ScannerAiConfig {
  final String mode;
  final bool cloudAllowed;
  final bool onDeviceAllowed;
  final bool categorize;

  const ScannerAiConfig({
    required this.mode,
    required this.cloudAllowed,
    required this.onDeviceAllowed,
    required this.categorize,
  });

  static const off = ScannerAiConfig(
    mode: 'off',
    cloudAllowed: false,
    onDeviceAllowed: false,
    categorize: false,
  );

  bool get enabled {
    if (mode == 'off') return false;
    if (mode == 'cloud') return cloudAllowed;
    if (mode == 'nano') return onDeviceAllowed;
    return false;
  }
}

class SettingsScannerEnricher implements ScannerEnricher {
  final ScannerAiConfig Function() readConfig;
  final Future<bool> Function()? allowNanoCall;
  final void Function()? onHostedLimit;
  final Duration timeout;

  const SettingsScannerEnricher(
    this.readConfig, {
    this.allowNanoCall,
    this.onHostedLimit,
    this.timeout = const Duration(seconds: 8),
  });

  @override
  bool shouldEnrich(ParseResult result) {
    final config = readConfig();
    if (!config.enabled) return false;
    final missingField =
        result.amountCents == null ||
        result.merchantName == null ||
        result.placeName == null;
    if (!config.categorize && !missingField && result.confidence >= 0.5) {
      return false;
    }
    if (result.confidence >= scannerHighConfidenceThreshold && !missingField) {
      return false;
    }
    return true;
  }

  @override
  Future<ParseResult> enrich(String body, ParseResult result) async {
    final config = readConfig();
    if (!config.enabled) return result;
    final backend = cloudBackend;
    final ai = await classifyNotification(
      body: body,
      mode: config.mode,
      hostedExtract: config.mode == 'cloud' && backend != null
          ? (text) async {
              try {
                return await backend.ai.extractNotification(body: text);
              } on CloudException catch (error) {
                if (error.kind == CloudErrorKind.plusRequired ||
                    error.kind == CloudErrorKind.quotaExceeded) {
                  onHostedLimit?.call();
                }
                rethrow;
              }
            }
          : null,
      allowNanoCall: allowNanoCall,
    ).timeout(timeout, onTimeout: () => null);
    if (ai == null) return result;
    return mergeAiIntoParse(result, ai);
  }
}
