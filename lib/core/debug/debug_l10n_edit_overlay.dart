import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:safaeh/safaeh.dart';
import 'package:share_plus/share_plus.dart' show ShareParams, SharePlus, XFile;

import '../layout/responsive_sheet.dart';
import '../widgets/toast.dart';
import 'debug_l10n_overrides.dart';

/// Hisab host wrapper around [SafaehL10nEditOverlay].
///
/// Wraps [child] so taps still reach the app. The banner is hidden while an
/// editor sheet is open so it does not cover the sheet.
class DebugL10nEditOverlay extends ConsumerStatefulWidget {
  const DebugL10nEditOverlay({
    super.key,
    required this.localeContext,
    required this.navigatorKey,
    required this.child,
  });

  /// Root [EasyLocalization] context used to reload translations after save.
  final BuildContext localeContext;

  /// Navigator used to host editor sheets above this overlay.
  final GlobalKey<NavigatorState> navigatorKey;

  /// App content. Must be the [child], not a Stack sibling — a full-screen
  /// sibling would win the hit test and block taps/navigation.
  final Widget child;

  @override
  ConsumerState<DebugL10nEditOverlay> createState() =>
      _DebugL10nEditOverlayState();
}

class _DebugL10nEditOverlayState extends ConsumerState<DebugL10nEditOverlay> {
  @override
  void initState() {
    super.initState();
    unawaited(DebugL10nOverrides.instance.hydrateEditorStore());
  }

  void _exitEditMode() {
    ref.read(debugL10nEditModeProvider.notifier).state = false;
    DebugL10nOverrides.instance.editMode = false;
    unawaited(DebugL10nOverrides.instance.save());
  }

  @override
  Widget build(BuildContext context) {
    return SafaehL10nEditOverlay(
      backend: HisabL10nBackend(localeContext: widget.localeContext),
      store: DebugL10nOverrides.instance.store,
      navigatorKey: widget.navigatorKey,
      onExit: _exitEditMode,
      onShare: shareHisabL10nOverrides,
      child: widget.child,
    );
  }
}

/// Export sheet used by the Hisab debug menu.
Future<void> showDebugL10nExportSheet(
  BuildContext context, {
  required String json,
}) {
  return showSafaeh<void>(
    context: context,
    title: 'Export localization overrides',
    floatingAppearance: resolvedSheetAppearance(context),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SingleChildScrollView(
            child: SelectableText(
              json,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: json));
                if (context.mounted) {
                  context.showSuccess('Copied to clipboard');
                }
              },
              child: const Text('Copy'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () =>
                  unawaited(shareHisabL10nOverrides(context, json)),
              child: const Text('Share'),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Host share callback for [SafaehL10nEditOverlay.onShare].
Future<void> shareHisabL10nOverrides(BuildContext context, String json) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  try {
    final file = XFile.fromData(
      Uint8List.fromList(utf8.encode(json)),
      mimeType: 'application/json',
      name: 'hisab_l10n_overrides.json',
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [file],
        text: 'Hisab localization overrides',
        sharePositionOrigin: origin,
      ),
    );
    return;
  } catch (e, st) {
    Log.debug('Share l10n overrides file failed', error: e, stackTrace: st);
  }
  try {
    await SharePlus.instance.share(
      ShareParams(text: json, sharePositionOrigin: origin),
    );
  } catch (e, st) {
    Log.debug('Share l10n overrides text failed', error: e, stackTrace: st);
    await Clipboard.setData(ClipboardData(text: json));
    if (!context.mounted) return;
    context.showSuccess('Share unavailable — copied to clipboard');
  }
}
