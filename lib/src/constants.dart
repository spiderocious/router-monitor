/// Single source of truth for every tunable in the app.
///
/// The native Kotlin worker keeps its own copy of the threshold values
/// (see [MifiLogic.kt]); if you change a number here, change it there too.
/// Both files point at each other in a comment so the pair stays in step.
class Config {
  Config._();

  // --- MiFi endpoint -------------------------------------------------------
  static const String mifiHost = '192.168.0.1';

  /// Status endpoint. A millisecond timestamp is appended as a cache-buster.
  static String statusUrl(int nowMillis) =>
      'http://$mifiHost/xml_action.cgi'
      '?method=get&module=duster&file=json_status_info$nowMillis';

  /// Hard timeout for a single fetch. The MiFi answers in well under a second
  /// on the LAN; anything slower is treated as unreachable.
  static const Duration fetchTimeout = Duration(seconds: 6);

  // --- Alert thresholds (the one place to edit them) -----------------------
  // Mirror of MifiLogic.kt — keep both in sync.

  /// Low battery fires at or below this percent while NOT charging.
  static const int lowThreshold = 20;

  /// Low alert re-arms once the battery charges OR rises above this percent.
  static const int lowRearmAbove = 25;

  /// Full alert fires at this percent while charging.
  static const int fullThreshold = 100;

  /// Full alert re-arms once unplugged OR the battery drops below this percent.
  static const int fullRearmBelow = 95;

  // --- Polling / refresh ---------------------------------------------------

  /// Foreground poll cadence while the app screen is visible.
  static const Duration foregroundPoll = Duration(seconds: 5);

  /// Background job period. 15 min is Android's hard minimum for WorkManager.
  static const Duration backgroundPeriod = Duration(minutes: 15);

  // --- Storage keys (shared with native via home_widget prefs) -------------
  // home_widget writes to the same SharedPreferences file the widget reads,
  // so these keys are visible to Kotlin too.
  static const String kPercent = 'battery_percent';
  static const String kCharging = 'charging';
  static const String kConnected = 'connected';
  static const String kReachable = 'reachable';
  static const String kLastOkMillis = 'last_ok_millis';

  // Alert bookkeeping (persisted so a restart never repeats an alert).
  static const String kLowArmed = 'low_armed';
  static const String kFullArmed = 'full_armed';

  /// Android notification channel.
  static const String channelId = 'mifi_battery_alerts';
  static const String channelName = 'MiFi battery alerts';
  static const int notifLowId = 1001;
  static const int notifFullId = 1002;
}
