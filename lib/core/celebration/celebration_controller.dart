import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/providers/settings_framework_providers.dart';
import '../debug/integration_test_mode.dart';
import '../platform/ui_perf.dart';
import 'celebration_dedupe.dart';
import 'celebration_kind.dart';

/// Queues one-shot celebration requests for [CelebrationHost].
class CelebrationController extends Notifier<CelebrationRequest?> {
  final List<CelebrationRequest> _queue = [];

  void request(CelebrationKind kind, {String? dedupeKey}) {
    final next = CelebrationRequest(kind, dedupeKey: dedupeKey);
    if (state == null) {
      state = next;
      return;
    }
    _queue.removeWhere((e) => e.kind == kind);
    if (_queue.length >= 2) _queue.removeAt(0);
    _queue.add(next);
  }

  void complete(CelebrationRequest request) {
    final active = state;
    if (active == null) return;
    if (active.kind != request.kind || active.at != request.at) return;
    if (_queue.isNotEmpty) {
      state = _queue.removeAt(0);
    } else {
      state = null;
    }
  }

  @override
  CelebrationRequest? build() => null;
}

final celebrationControllerProvider =
    NotifierProvider<CelebrationController, CelebrationRequest?>(
      CelebrationController.new,
    );

/// Gate + optional dedupe, then enqueue a celebration.
Future<void> fireCelebration(
  WidgetRef ref,
  CelebrationKind kind, {
  String? dedupeKey,
}) async {
  // Flame game ticks forever; skip in integration tests so pumpAndSettle works.
  if (isIntegrationTestMode) return;
  if (UiPerf.preferReducedChromeMotion) return;
  if (!ref.read(extraAnimationsEnabledProvider)) return;
  if (dedupeKey != null) {
    final claimed = await CelebrationDedupe.instance.tryClaim(dedupeKey);
    if (!claimed) return;
  }
  ref
      .read(celebrationControllerProvider.notifier)
      .request(kind, dedupeKey: dedupeKey);
}
