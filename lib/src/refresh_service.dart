import 'alerts.dart';
import 'mifi_client.dart';
import 'notifications.dart';
import 'store.dart';

/// Outcome of one refresh, for the UI to render.
class RefreshOutcome {
  final Snapshot snapshot;
  final String? error; // null when reachable
  const RefreshOutcome(this.snapshot, this.error);
}

/// One full foreground refresh cycle:
///   fetch (Wi-Fi bound) -> parse -> persist -> evaluate alerts -> notify.
///
/// A failed/stale fetch updates only the "reachable=false" flag (keeping the
/// last good reading) and NEVER evaluates alerts, so no alert can fire off a
/// bad read. The background equivalent lives in native Kotlin (`RefreshWorker`)
/// so it runs with no Flutter engine; this one keeps the visible screen live
/// and shares the same persisted alert state.
class RefreshService {
  static Future<RefreshOutcome> refreshOnce() async {
    final result = await MifiClient.fetch();

    if (!result.reachable) {
      await Store.markUnreachable();
      return RefreshOutcome(await Store.load(), result.error ?? 'unreachable');
    }

    final status = result.status!;
    await Store.saveReading(status);

    // Alerts — evaluate against persisted armed-flags, then persist again.
    final state = await Store.loadAlertState();
    final decision = AlertEvaluator.evaluate(status, state);
    await Store.saveAlertState(state);

    if (decision.fireLow) {
      await Notifications.showLow(status.percent);
    }
    if (decision.fireFull) {
      await Notifications.showFull();
    }

    return RefreshOutcome(await Store.load(), null);
  }
}
