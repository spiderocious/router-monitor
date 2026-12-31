package com.feranmi.mifi_battery

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * The home-screen widget. Renders the last reading from the shared store:
 * percentage, progress bar (coloured by state), "Charging"/"Not charging",
 * and the time of the last reading. Tapping the body OPENS THE APP; the small
 * refresh chip refreshes in place via WorkManager. When the MiFi is
 * unreachable it keeps the last reading + time and shows "not reachable".
 *
 * The periodic refresh is NOT scheduled/cancelled here — it's owned by
 * RefreshScheduler and driven from the app + boot, so alerts work with no
 * widget on screen. (onEnabled schedules as a convenience; onDisabled does
 * NOT cancel.)
 */
class BatteryWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            render(context, appWidgetManager, id)
        }
    }

    override fun onEnabled(context: Context) {
        // First widget added: make sure the background job exists.
        RefreshScheduler.schedulePeriodic(context)
        // Kick an immediate refresh so a freshly-added widget isn't blank.
        RefreshScheduler.refreshNow(context)
    }

    // NOTE: intentionally NO onDisabled cancel — alerts must keep running.

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) {
            RefreshScheduler.refreshNow(context)
            refreshAll(context)
        }
    }

    private fun render(context: Context, mgr: AppWidgetManager, id: Int) {
        val store = NativeStore(context)
        val views = RemoteViews(context.packageName, R.layout.battery_widget)

        val reachable = store.reachable()
        val hasReading = store.hasReading()
        val percent = store.percent()
        val charging = store.charging()

        views.setTextViewText(
            R.id.widget_percent,
            if (hasReading) "$percent%" else "—",
        )

        // Pick the colour-coded bar: red if low & not charging, green if
        // charging, teal otherwise, grey if unreachable. Show that one bar,
        // hide the rest, and set its progress. (Runtime tint isn't remotable
        // before API 31, so we toggle pre-tinted bars instead.)
        val activeBar = when {
            !reachable -> R.id.bar_grey
            charging -> R.id.bar_teal
            percent <= MifiConfig.LOW_THRESHOLD -> R.id.bar_red
            percent <= 40 -> R.id.bar_amber
            else -> R.id.bar_green
        }
        val value = if (hasReading) percent else 0
        for (barId in BAR_IDS) {
            views.setViewVisibility(barId, if (barId == activeBar) View.VISIBLE else View.GONE)
            views.setProgressBar(barId, 100, value, false)
        }

        val state = when {
            !hasReading -> "—"
            charging -> "Charging"
            else -> "Not charging"
        }
        views.setTextViewText(R.id.widget_state, state)

        val timeText = when {
            !hasReading -> ""
            !reachable -> "MiFi not reachable · ${formatTime(store.lastOkMillis())}"
            else -> formatTime(store.lastOkMillis())
        }
        views.setTextViewText(R.id.widget_time, timeText)

        // Body tap -> open the app. Refresh chip -> in-place refresh.
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context))
        views.setOnClickPendingIntent(R.id.widget_refresh, refreshPendingIntent(context))

        mgr.updateAppWidget(id, views)
    }

    private fun formatTime(millis: Long): String {
        if (millis <= 0L) return ""
        return SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(millis))
    }

    private fun openAppPendingIntent(context: Context): PendingIntent {
        val launch = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
            ?: Intent(context, MainActivity::class.java)
        return PendingIntent.getActivity(
            context, 1, launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun refreshPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, BatteryWidgetProvider::class.java).apply {
            action = ACTION_REFRESH
        }
        return PendingIntent.getBroadcast(
            context, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    companion object {
        const val ACTION_REFRESH = "com.feranmi.mifi_battery.ACTION_WIDGET_REFRESH"

        private val BAR_IDS = intArrayOf(
            R.id.bar_teal, R.id.bar_green, R.id.bar_amber, R.id.bar_red, R.id.bar_grey,
        )

        /** Re-render every instance of this widget from the current store. */
        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, BatteryWidgetProvider::class.java)
            val ids = mgr.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            val intent = Intent(context, BatteryWidgetProvider::class.java).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            }
            context.sendBroadcast(intent)
        }
    }
}
