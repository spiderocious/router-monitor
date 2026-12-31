import 'alerts.dart';
import 'mifi_client.dart';
import 'notifications.dart';
import 'reading_log.dart';
import 'store.dart';

/// Outcome of one refresh, for the UI to render.
class RefreshOutcome {
  final Snapshot snapshot;
  final String? error; // null when reachable
  const RefreshOutcome(this.snapshot, this.error);
}

/// One full foreground refresh cycle:
///   fetch (Wi-Fi bound) -> parse -> persist -> log -> evaluate alerts -> notify.
///
/// A failed/stale fetch updates only the "reachable=false" flag (keeping the
/// last good reading), logs a gap marker, and NEVER evaluates alerts, so no
/// alert can fire off a bad read. The background equivalent lives in native
/// Kotlin (`RefreshWorker`) so it runs with no Flutter engine; it logs to the
/// same SQLite file (`RefreshLog.kt`). This one keeps the visible screen live.
class RefreshService {
  static Future<RefreshOutcome> refreshOnce() async {
    final result = await MifiClient.fetch();
    final now = DateTime.now().millisecondsSinceEpoch;

    if (!result.reachable) {
      await Store.markUnreachable();
      final snap = await Store.load();
      // Log the gap so the history/forecast can see outages.
      await ReadingLog.instance.insert(
        status: null,
        reachable: false,
        lastPercent: snap.percent,
        lastCharging: snap.charging,
        atMillis: now,
      );
      return RefreshOutcome(snap, result.error ?? 'unreachable');
    }

    final status = result.status!;
    await Store.saveReading(status);
    await ReadingLog.instance.insert(
      status: status,
      reachable: true,
      lastPercent: status.percent,
      lastCharging: status.charging,
      atMillis: now,
    );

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
