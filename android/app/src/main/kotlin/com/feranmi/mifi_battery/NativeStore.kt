package com.feranmi.mifi_battery

import android.content.Context

/**
 * Reads/writes the same SharedPreferences file home_widget uses
 * ("HomeWidgetPreferences"), so the native worker, the widget, and the Flutter
 * side all share one source of truth. Keys match Config/MifiConfig exactly.
 */
class NativeStore(context: Context) {
    private val prefs =
        context.getSharedPreferences(MifiConfig.PREFS, Context.MODE_PRIVATE)

    fun saveReading(s: MifiStatus, nowMillis: Long) {
        prefs.edit()
            .putInt(MifiConfig.K_PERCENT, s.percent)
            .putBoolean(MifiConfig.K_CHARGING, s.charging)
            .putBoolean(MifiConfig.K_CONNECTED, s.connected)
            .putBoolean(MifiConfig.K_REACHABLE, true)
            .putLong(MifiConfig.K_LAST_OK, nowMillis)
            .apply()
    }

    fun markUnreachable() {
        prefs.edit().putBoolean(MifiConfig.K_REACHABLE, false).apply()
    }

    fun loadAlertState(): AlertState = AlertState(
        lowArmed = prefs.getBoolean(MifiConfig.K_LOW_ARMED, true),
        fullArmed = prefs.getBoolean(MifiConfig.K_FULL_ARMED, true),
    )

    fun saveAlertState(s: AlertState) {
        prefs.edit()
            .putBoolean(MifiConfig.K_LOW_ARMED, s.lowArmed)
            .putBoolean(MifiConfig.K_FULL_ARMED, s.fullArmed)
            .apply()
    }

    // For the widget to render last-known values.
    fun percent() = prefs.getInt(MifiConfig.K_PERCENT, 0)
    fun charging() = prefs.getBoolean(MifiConfig.K_CHARGING, false)
    fun reachable() = prefs.getBoolean(MifiConfig.K_REACHABLE, false)
    fun lastOkMillis() = prefs.getLong(MifiConfig.K_LAST_OK, 0L)
    fun hasReading() = lastOkMillis() > 0L
}
