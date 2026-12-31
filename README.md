# MiFi Battery

A small personal Android app (Flutter) that shows my Airtel MiFi's battery
percentage and charging state in a **home-screen widget** and a **live screen**,
and sends a notification when the battery is **low** or **full**.

LAN-only, no servers, no analytics, nothing leaves the phone. Sideloaded on my
own device, not for the Play Store.

---

## What it does

- **Widget** (compact, resizable, good at 2×1): percentage, state, a thin
  state-coloured bar, and the time of the last reading. **Tap the body to open
  the app**; the small refresh chip refreshes in place. If the MiFi is
  unreachable it keeps the last reading + time and shows "not reachable".
- **App — Now tab**: a live battery readout (state-coloured), polled every 5 s
  while the screen is open.
- **App — History tab**: every reading is logged to a local SQLite history
  (foreground polls *and* the 15-min background checks). Shows a battery-over-time
  chart (6h / 24h / 7d), a drain/charge rate, min–max range, sample counts, and a
  **runtime forecast**: a linear fit of the recent trend gives "≈ X left" (or
  "≈ X to full" when charging), drawn as a dotted projection to 0%/100% on the
  chart, with an honest confidence label. History is kept ~30 days, then pruned.
- **App — Logs tab**: the raw readings as a table (date, %, status) with a
  **View** button per row (a bottom sheet showing the exact timestamp, fields,
  and the delta from the previous reading). A **text filter** matches date or
  percentage; a **"Unique % only"** checkbox collapses consecutive same-%
  readings to the first of each run (so a flat stretch shows one row, but the
  same % reached again later still appears). **Export** copies the currently
  shown rows to the clipboard as CSV (filtered set if a filter/toggle is on,
  otherwise everything).
- **Notifications**:
  - *Low* — at or below 20% and not charging. Fires once per discharge;
    re-arms when it charges or rises above 25%.
  - *Full* — 100% while charging. Fires once per charge; re-arms when
    unplugged or below 95%.
  - Alert state is persisted, so a restart never repeats an alert. A failed or
    stale reading never triggers an alert.
- **Background refresh** every 15 min (Android's minimum) via WorkManager —
  runs with no widget present and **survives a reboot**.

## How it's built

The MiFi reading is fetched over **Wi-Fi explicitly** (bound to the Wi-Fi
`Network` in native Kotlin), so it works even with mobile data or a VPN on.
Cleartext HTTP is allowed **only** for `192.168.0.1`
(`res/xml/network_security_config.xml`).

The parse + alert logic lives in both Dart (`lib/src/`) for the live screen and
Kotlin (`MifiLogic.kt`) for the headless background worker, and both are unit
tested so the two paths behave identically.

```
lib/src/constants.dart        thresholds + keys (one place to edit)
lib/src/status.dart           parse the JSON response
lib/src/alerts.dart           low/full alert state machine
lib/src/mifi_client.dart      calls native Wi-Fi-bound fetch
lib/src/store.dart            persistence (shared with the widget)
lib/src/notifications.dart    channel + low/full notifications
lib/src/refresh_service.dart  one foreground refresh cycle (+ logs the reading)
lib/src/reading_log.dart      SQLite history of every reading (shared w/ native)
lib/src/forecast.dart         runtime forecast (linear fit of recent trend)
lib/src/ui/                   theme, Now screen, History/dashboard screen, charts
lib/main.dart                 nav shell (Now / History), schedules the bg job

android/.../RefreshLog.kt     native worker logs to the SAME SQLite file

android/app/src/main/kotlin/com/feranmi/mifi_battery/
  MifiLogic.kt            Kotlin mirror of parse + alerts (+ thresholds)
  MifiFetcher.kt          Wi-Fi-bound HTTP GET
  NativeStore.kt          reads/writes the shared prefs file
  Notifier.kt             native notification channel + alerts
  RefreshWorker.kt        the 15-min background cycle
  RefreshScheduler.kt     WorkManager scheduling
  BootReceiver.kt         reschedule on boot / app update
  BatteryWidgetProvider.kt the home-screen widget
  MainActivity.kt         method channels (fetch + scheduling)
```

## The MiFi endpoint

```
GET http://192.168.0.1/xml_action.cgi?method=get&module=duster&file=json_status_info<ms>
```

Plain HTTP, LAN only, **no login** (confirmed with cookie-less `curl`). The
`<ms>` suffix is a cache-buster. Relevant fields (all strings):

```json
{"battery_connect":"1","battery_charging":"0","battery_charge":"0","battery_percent":"80"}
```

Only GETs to this endpoint; no MiFi settings are ever changed.

---

## Build

Prereqs (already set up on my machine): Flutter 3.41+, Android SDK with
platform 35 + build-tools 35.0.0, JDK 17 (Flutter's Gradle JDK —
`flutter config --jdk-dir "/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home"`).

```bash
flutter pub get
flutter build apk --release        # -> build/app/outputs/flutter-apk/app-release.apk
```

Verify the signature:

```bash
"$ANDROID_HOME"/build-tools/35.0.0/apksigner verify --verbose \
  build/app/outputs/flutter-apk/app-release.apk
```

### Signing

Release builds are signed with a stable keystore so `adb install -r` updates
keep working. The keystore (`android/app/mifi-release.jks`) and its passwords
(`android/key.properties`) are **gitignored** — keep them safe; losing them
means a future update can't replace an installed build (you'd have to uninstall
first). If `key.properties` is missing, the build falls back to debug keys.

## Install

```bash
# phone connected over USB with debugging on:
adb install -r build/app/outputs/flutter-apk/app-release.apk
# or just:
flutter install
```

Sideloading manually: copy the APK to the phone and open it (allow
"install unknown apps" for your file manager).

After install: add the widget from the launcher's widget tray, and when the app
first opens, allow notifications when prompted (Android 13+). Refusing is fine —
everything else keeps working, you just won't get the low/full alerts.

## Change the thresholds

All four thresholds are constants in **one** place — edit both mirrors:

- `lib/src/constants.dart` → `Config.lowThreshold`, `lowRearmAbove`,
  `fullThreshold`, `fullRearmBelow`
- `android/.../MifiLogic.kt` → `MifiConfig.LOW_THRESHOLD`, `LOW_REARM_ABOVE`,
  `FULL_THRESHOLD`, `FULL_REARM_BELOW`

Then rebuild. (The two files reference each other in comments so they stay in
step.)

## Tests

```bash
flutter test                                  # Dart: parsing + alerts + forecast
cd android && ./gradlew :app:testDebugUnitTest # Kotlin: parsing + alerts (bg path)
```

Coverage: parsing (normal, charging, HTML/garbage, out-of-range), the alert
logic (fires once, re-arms, ignores failed/stale reads), and the forecaster
(rate fit, time-to-empty/full, segment isolation, ignores unreachable gaps).
