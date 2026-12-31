package com.feranmi.mifi_battery

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters

/**
 * The headless background cycle, run by WorkManager every 15 min (and on a
 * tap-to-refresh from the widget). Runs with NO Flutter engine, so alerts and
 * widget updates work even when the app is closed and no widget is present.
 *
 *   fetch (Wi-Fi bound) -> parse -> persist -> evaluate alerts -> notify
 *                                            -> refresh widget
 *
 * A failed/stale fetch only flips reachable=false (keeping the last good
 * reading) and NEVER evaluates alerts.
 */
class RefreshWorker(context: Context, params: WorkerParameters) :
    Worker(context, params) {

    override fun doWork(): Result {
        val ctx = applicationContext
        val store = NativeStore(ctx)
        Notifier.ensureChannel(ctx)

        val now = System.currentTimeMillis()
        val body: String = try {
            MifiFetcher.fetch(ctx, MifiConfig.statusUrl(now), MifiConfig.FETCH_TIMEOUT_MS)
        } catch (e: Exception) {
            store.markUnreachable()
            // Log the gap so the history/forecast sees the outage.
            RefreshLog.log(ctx, now, store.percent(), store.charging(), reachable = false)
            BatteryWidgetProvider.refreshAll(ctx)
            // Transient (Wi-Fi off, timeout) — let WorkManager keep its cadence.
            return Result.success()
        }

        val status: MifiStatus = try {
            StatusParser.parse(body)
        } catch (e: StatusParseException) {
            // Reachable but unusable response: treat like unreachable, no alerts.
            store.markUnreachable()
            RefreshLog.log(ctx, now, store.percent(), store.charging(), reachable = false)
            BatteryWidgetProvider.refreshAll(ctx)
            return Result.success()
        }

        store.saveReading(status, now)
        RefreshLog.log(ctx, now, status.percent, status.charging, reachable = true)

        val state = store.loadAlertState()
        val decision = AlertEvaluator.evaluate(status, state)
        store.saveAlertState(state)

        if (decision.fireLow) Notifier.showLow(ctx, status.percent)
        if (decision.fireFull) Notifier.showFull(ctx)

        BatteryWidgetProvider.refreshAll(ctx)
        return Result.success()
    }
}
