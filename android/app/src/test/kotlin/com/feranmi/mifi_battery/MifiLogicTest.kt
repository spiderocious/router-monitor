package com.feranmi.mifi_battery

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * JVM unit tests for the native parse + alert logic. These mirror the Dart
 * tests (test/status_test.dart, test/alerts_test.dart) so the background path
 * behaves identically to the UI path.
 */
class StatusParserTest {
    @After fun reset() { StatusParser.chargeSource = ChargeSource.CHARGING }

    @Test fun parsesRealBaseline() {
        val body = """{"pc_valid":"0","battery_connect":"1","battery_charging":"0",
            "battery_charge":"0","battery_percent":"80","login_status":"0"}"""
        val s = StatusParser.parse(body)
        assertEquals(80, s.percent)
        assertFalse(s.charging)
        assertTrue(s.connected)
    }

    @Test fun parsesCharging() {
        val s = StatusParser.parse(
            """{"battery_connect":"1","battery_charging":"1","battery_percent":"42"}""")
        assertEquals(42, s.percent)
        assertTrue(s.charging)
    }

    @Test fun boundaries() {
        assertEquals(0, StatusParser.parse(
            """{"battery_percent":"0","battery_charging":"0"}""").percent)
        assertEquals(100, StatusParser.parse(
            """{"battery_percent":"100","battery_charging":"1"}""").percent)
    }

    @Test fun chargeFallbackNonZero() {
        StatusParser.chargeSource = ChargeSource.CHARGE
        val s = StatusParser.parse(
            """{"battery_charging":"0","battery_charge":"3","battery_percent":"70"}""")
        assertTrue(s.charging)
    }

    @Test fun chargeFallbackZero() {
        StatusParser.chargeSource = ChargeSource.CHARGE
        val s = StatusParser.parse(
            """{"battery_charging":"0","battery_charge":"0","battery_percent":"70"}""")
        assertFalse(s.charging)
    }

    @Test(expected = StatusParseException::class)
    fun htmlThrows() { StatusParser.parse("<!DOCTYPE html><html>login</html>") }

    @Test(expected = StatusParseException::class)
    fun emptyThrows() { StatusParser.parse("") }

    @Test(expected = StatusParseException::class)
    fun garbageThrows() { StatusParser.parse("not json") }

    @Test(expected = StatusParseException::class)
    fun truncatedThrows() { StatusParser.parse("""{"battery_percent":"80"""") }

    @Test(expected = StatusParseException::class)
    fun arrayThrows() { StatusParser.parse("[1,2,3]") }

    @Test(expected = StatusParseException::class)
    fun missingPercentThrows() { StatusParser.parse("""{"battery_charging":"0"}""") }

    @Test(expected = StatusParseException::class)
    fun nonNumericThrows() { StatusParser.parse("""{"battery_percent":"abc"}""") }

    @Test(expected = StatusParseException::class)
    fun over100Throws() { StatusParser.parse("""{"battery_percent":"150"}""") }

    @Test(expected = StatusParseException::class)
    fun negativeThrows() { StatusParser.parse("""{"battery_percent":"-5"}""") }
}

class AlertEvaluatorTest {
    private fun reading(p: Int, charging: Boolean) =
        MifiStatus(percent = p, charging = charging, connected = true)

    @Test fun lowFiresOnceThenDisarms() {
        val s = AlertState()
        assertTrue(AlertEvaluator.evaluate(reading(20, false), s).fireLow)
        assertFalse(s.lowArmed)
        assertFalse(AlertEvaluator.evaluate(reading(12, false), s).fireLow)
    }

    @Test fun lowNotAboveThreshold() {
        assertFalse(AlertEvaluator.evaluate(reading(21, false), AlertState()).fireLow)
    }

    @Test fun lowNotWhenCharging() {
        assertFalse(AlertEvaluator.evaluate(reading(10, true), AlertState()).fireLow)
    }

    @Test fun lowRearmsOnCharge() {
        val s = AlertState()
        AlertEvaluator.evaluate(reading(15, false), s)
        AlertEvaluator.evaluate(reading(16, true), s)
        assertTrue(s.lowArmed)
        assertTrue(AlertEvaluator.evaluate(reading(14, false), s).fireLow)
    }

    @Test fun lowRearmsAbove25() {
        val s = AlertState()
        AlertEvaluator.evaluate(reading(18, false), s)
        AlertEvaluator.evaluate(reading(26, false), s)
        assertTrue(s.lowArmed)
    }

    @Test fun lowDoesNotRearmAt25() {
        val s = AlertState()
        AlertEvaluator.evaluate(reading(18, false), s)
        AlertEvaluator.evaluate(reading(25, false), s)
        assertFalse(s.lowArmed)
    }

    @Test fun fullFiresOnce() {
        val s = AlertState()
        assertTrue(AlertEvaluator.evaluate(reading(100, true), s).fireFull)
        assertFalse(AlertEvaluator.evaluate(reading(100, true), s).fireFull)
    }

    @Test fun fullNotWhenNotCharging() {
        assertFalse(AlertEvaluator.evaluate(reading(100, false), AlertState()).fireFull)
    }

    @Test fun fullNotBelow100() {
        assertFalse(AlertEvaluator.evaluate(reading(99, true), AlertState()).fireFull)
    }

    @Test fun fullRearmsOnUnplug() {
        val s = AlertState()
        AlertEvaluator.evaluate(reading(100, true), s)
        AlertEvaluator.evaluate(reading(100, false), s)
        assertTrue(s.fullArmed)
        assertTrue(AlertEvaluator.evaluate(reading(100, true), s).fireFull)
    }

    @Test fun fullRearmsBelow95() {
        val s = AlertState()
        AlertEvaluator.evaluate(reading(100, true), s)
        AlertEvaluator.evaluate(reading(94, true), s)
        assertTrue(s.fullArmed)
    }

    @Test fun fullDoesNotRearmAt95() {
        val s = AlertState()
        AlertEvaluator.evaluate(reading(100, true), s)
        AlertEvaluator.evaluate(reading(95, true), s)
        assertFalse(s.fullArmed)
    }

    @Test fun nullReadingNeverFiresOrChangesState() {
        val s = AlertState(lowArmed = true, fullArmed = true)
        val d = AlertEvaluator.evaluate(null, s)
        assertFalse(d.any)
        assertTrue(s.lowArmed)
        assertTrue(s.fullArmed)
    }

    @Test fun nullReadingCannotRearm() {
        val s = AlertState(lowArmed = false, fullArmed = false)
        AlertEvaluator.evaluate(null, s)
        assertFalse(s.lowArmed)
        assertFalse(s.fullArmed)
    }
}
