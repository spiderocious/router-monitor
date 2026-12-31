package com.feranmi.mifi_battery

import org.json.JSONObject
import org.json.JSONTokener

/**
 * Pure parsing + alert logic, mirroring the Dart side (lib/src/status.dart,
 * lib/src/alerts.dart, lib/src/constants.dart). This is what the headless
 * background worker uses, so it must behave identically to the UI path.
 *
 * Thresholds here are the Kotlin mirror of Config in constants.dart —
 * keep both in sync.
 */
object MifiConfig {
    const val LOW_THRESHOLD = 20
    const val LOW_REARM_ABOVE = 25
    const val FULL_THRESHOLD = 100
    const val FULL_REARM_BELOW = 95

    const val HOST = "192.168.0.1"
    fun statusUrl(nowMillis: Long): String =
        "http://$HOST/xml_action.cgi?method=get&module=duster&file=json_status_info$nowMillis"

    const val FETCH_TIMEOUT_MS = 6000

    // SharedPreferences keys (home_widget's "HomeWidgetPreferences" file).
    const val PREFS = "HomeWidgetPreferences"
    const val K_PERCENT = "battery_percent"
    const val K_CHARGING = "charging"
    const val K_CONNECTED = "connected"
    const val K_REACHABLE = "reachable"
    const val K_LAST_OK = "last_ok_millis"
    const val K_LOW_ARMED = "low_armed"
    const val K_FULL_ARMED = "full_armed"

    const val CHANNEL_ID = "mifi_battery_alerts"
    const val CHANNEL_NAME = "MiFi battery alerts"
    const val NOTIF_LOW_ID = 1001
    const val NOTIF_FULL_ID = 1002
}

/** Which raw field decides "charging" — mirror of Status.chargeSource in Dart. */
enum class ChargeSource { CHARGING, CHARGE }

data class MifiStatus(
    val percent: Int,
    val charging: Boolean,
    val connected: Boolean,
)

class StatusParseException(message: String) : Exception(message)

object StatusParser {
    /** Flip to CHARGE if battery_charging turns out never to flip on-device. */
    var chargeSource: ChargeSource = ChargeSource.CHARGING

    fun parse(body: String): MifiStatus {
        val trimmed = body.trimStart()
        if (!trimmed.startsWith("{")) {
            throw StatusParseException("response is not a JSON object")
        }
        val root = try {
            JSONTokener(body).nextValue()
        } catch (e: Exception) {
            throw StatusParseException("invalid JSON: ${e.message}")
        }
        if (root !is JSONObject) {
            throw StatusParseException("JSON root is not an object")
        }

        val percent = requireInt(root, "battery_percent")
        if (percent < 0 || percent > 100) {
            throw StatusParseException("battery_percent out of range: $percent")
        }
        val connected = flag(root, "battery_connect")
        val charging = when (chargeSource) {
            ChargeSource.CHARGING -> flag(root, "battery_charging")
            ChargeSource.CHARGE -> intOr(root, "battery_charge", 0) != 0
        }
        return MifiStatus(percent = percent, charging = charging, connected = connected)
    }

    private fun flag(o: JSONObject, key: String): Boolean {
        if (!o.has(key)) return false
        val s = o.get(key).toString().trim().lowercase()
        return s == "1" || s == "true" || s == "yes"
    }

    private fun requireInt(o: JSONObject, key: String): Int {
        if (!o.has(key)) throw StatusParseException("missing field: $key")
        val raw = o.get(key).toString().trim()
        return raw.toIntOrNull()
            ?: throw StatusParseException("field $key is not an int: $raw")
    }

    private fun intOr(o: JSONObject, key: String, fallback: Int): Int {
        if (!o.has(key)) return fallback
        return o.get(key).toString().trim().toIntOrNull() ?: fallback
    }
}

/** Mutable armed-flags, persisted so a restart never repeats an alert. */
data class AlertState(var lowArmed: Boolean = true, var fullArmed: Boolean = true)

data class AlertDecision(val fireLow: Boolean = false, val fireFull: Boolean = false) {
    val any: Boolean get() = fireLow || fireFull
}

object AlertEvaluator {
    /**
     * Evaluate one reading, mutating [state] and returning what to fire.
     * A null reading (failed/stale fetch) is a no-op and never alters state.
     * Identical rules to the Dart AlertEvaluator.
     */
    fun evaluate(reading: MifiStatus?, state: AlertState): AlertDecision {
        if (reading == null) return AlertDecision()
        val p = reading.percent
        val charging = reading.charging

        if (!state.lowArmed && (charging || p > MifiConfig.LOW_REARM_ABOVE)) {
            state.lowArmed = true
        }
        if (!state.fullArmed && (!charging || p < MifiConfig.FULL_REARM_BELOW)) {
            state.fullArmed = true
        }

        var fireLow = false
        var fireFull = false
        if (state.lowArmed && !charging && p <= MifiConfig.LOW_THRESHOLD) {
            fireLow = true
            state.lowArmed = false
        }
        if (state.fullArmed && charging && p >= MifiConfig.FULL_THRESHOLD) {
            fireFull = true
            state.fullArmed = false
        }
        return AlertDecision(fireLow, fireFull)
    }
}
