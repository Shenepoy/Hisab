import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:safaeh/safaeh.dart';

import '../widgets/app_fab.dart';
import 'dev_print_logs.dart';
import 'is_flutter_test.dart';

/// Initializes [MarionetteBinding] in debug (non-test), else the stock binding.
///
/// Must be the only [WidgetsBinding] init in the process — see Marionette
/// "single-binding rule". Skipped under `FLUTTER_TEST` so widget/integration
/// harnesses keep their own binding.
void ensureHisabWidgetsBinding() {
  if (kDebugMode && !isFlutterTest) {
    final logCollector = PrintLogCollector();
    MarionetteBinding.ensureInitialized(
      MarionetteConfiguration(
        isInteractiveWidget: (type) => type == AppFab,
        extractText: (element) {
          final widget = element.widget;
          if (widget is SafaehUserText) return widget.data;
          if (widget is AppFab) {
            return widget.tooltip ?? widget.semanticsLabel ?? widget.label;
          }
          return null;
        },
        logCollector: logCollector,
      ),
    );
    _hookDebugPrint(logCollector);
  } else {
    WidgetsFlutterBinding.ensureInitialized();
    if (kDebugMode) {
      _hookDebugPrint(null);
    }
  }
}

void _hookDebugPrint(PrintLogCollector? marionetteLogs) {
  final defaultDebugPrint = debugPrint;
  debugPrint = (message, {wrapWidth}) {
    if (message != null) {
      marionetteLogs?.addLog(message);
      devPrintLogBuffer.add(message);
    }
    defaultDebugPrint(message, wrapWidth: wrapWidth);
  };
}
