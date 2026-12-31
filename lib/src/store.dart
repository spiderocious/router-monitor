import 'package:home_widget/home_widget.dart';

import 'alerts.dart';
import 'constants.dart';
import 'status.dart';

/// A reading plus when it was taken and whether the MiFi was reachable.
class Snapshot {
  final int percent;
  final bool charging;
  final bool connected;
  final bool reachable;
  final DateTime? lastOk;

  const Snapshot({
    required this.percent,
    required this.charging,
    required this.connected,
    required this.reachable,
    required this.lastOk,
  });

  static const Snapshot empty = Snapshot(
    percent: 0,
    charging: false,
    connected: false,
    reachable: false,
    lastOk: null,
  );

  bool get hasReading => lastOk != null;
}

/// Single persistence layer, backed by home_widget's SharedPreferences file
/// (`HomeWidgetPreferences`).
///
/// Everything — last reading, reachable flag, alert armed-flags — lives in this
/// one file so the Flutter screen, the native home-screen widget
/// (`BatteryWidgetProvider`) and the native background worker (`RefreshWorker`)
/// all read and write the SAME values. Keys are stored WITHOUT a prefix, so
/// Kotlin reads them straight from `getSharedPreferences("HomeWidgetPreferences")`.
class Store {
  /// Native AppWidgetProvider class name home_widget pokes to refresh.
  static const String widgetName = 'BatteryWidgetProvider';

  /// Save a successful reading and refresh the widget.
  static Future<void> saveReading(Status s) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await HomeWidget.saveWidgetData<int>(Config.kPercent, s.percent);
    await HomeWidget.saveWidgetData<bool>(Config.kCharging, s.charging);
    await HomeWidget.saveWidgetData<bool>(Config.kConnected, s.connected);
    await HomeWidget.saveWidgetData<bool>(Config.kReachable, true);
    await HomeWidget.saveWidgetData<int>(Config.kLastOkMillis, now);
    await _refreshWidget();
  }

  /// Mark the MiFi unreachable WITHOUT overwriting the last good reading/time.
  static Future<void> markUnreachable() async {
    await HomeWidget.saveWidgetData<bool>(Config.kReachable, false);
    await _refreshWidget();
  }

  static Future<Snapshot> load() async {
    final ms = await HomeWidget.getWidgetData<int>(Config.kLastOkMillis);
    return Snapshot(
      percent: await HomeWidget.getWidgetData<int>(Config.kPercent) ?? 0,
      charging: await HomeWidget.getWidgetData<bool>(Config.kCharging) ?? false,
      connected:
          await HomeWidget.getWidgetData<bool>(Config.kConnected) ?? false,
      reachable:
          await HomeWidget.getWidgetData<bool>(Config.kReachable) ?? false,
      lastOk: ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms),
    );
  }

  // --- Alert armed-flags (persisted so a restart never repeats an alert) ----

  static Future<AlertState> loadAlertState() async {
    return AlertState(
      lowArmed: await HomeWidget.getWidgetData<bool>(Config.kLowArmed) ?? true,
      fullArmed: await HomeWidget.getWidgetData<bool>(Config.kFullArmed) ?? true,
    );
  }

  static Future<void> saveAlertState(AlertState s) async {
    await HomeWidget.saveWidgetData<bool>(Config.kLowArmed, s.lowArmed);
    await HomeWidget.saveWidgetData<bool>(Config.kFullArmed, s.fullArmed);
  }

  static Future<void> _refreshWidget() =>
      HomeWidget.updateWidget(name: widgetName, androidName: widgetName);
}
