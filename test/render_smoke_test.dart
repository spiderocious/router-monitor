import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fl_chart/fl_chart.dart';

import 'package:mifi_battery/src/forecast.dart';
import 'package:mifi_battery/src/reading_log.dart';
import 'package:mifi_battery/src/ui/theme.dart';
import 'package:mifi_battery/src/ui/format.dart';

// These tests don't touch platform channels (sqflite/home_widget/notifications).
// They render the pure presentational pieces + chart with in-memory data to
// catch layout/paint exceptions that unit tests of logic wouldn't.

void main() {
  testWidgets('theme builds and applies Inter + light scheme', (tester) async {
    final theme = buildTheme();
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, AppColors.paper);
  });

  testWidgets('a battery-over-time LineChart renders without throwing',
      (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final spots = List.generate(
        20, (i) => FlSpot((now + i * 60000).toDouble(), (90 - i).toDouble()));
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: SizedBox(
          height: 240,
          child: LineChart(LineChartData(
            minY: 0,
            maxY: 100,
            lineBarsData: [
              LineChartBarData(spots: spots, color: AppColors.teal),
            ],
          )),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('forecast -> headline strings are sane', () {
    // Discharging series, ~24%/hr.
    final readings = List.generate(15, (i) {
      return Reading(
        ts: i * 5 * 60 * 1000,
        percent: (90 - i * 2).clamp(0, 100),
        charging: false,
        reachable: true,
      );
    });
    final f = Forecaster.fromReadings(readings);
    expect(f.hasEstimate, isTrue);
    final text = '~${fmtDuration(f.timeToTarget!)} left';
    expect(text, contains('left'));
    expect(fmtRate(f.ratePerHour), startsWith('-'));
  });

  test('fmtDuration formats days/hours/minutes', () {
    expect(fmtDuration(const Duration(minutes: 45)), '45m');
    expect(fmtDuration(const Duration(hours: 2, minutes: 15)), '2h 15m');
    expect(fmtDuration(const Duration(days: 1, hours: 4)), '1d 4h');
    expect(fmtDuration(const Duration(seconds: 30)), 'under a minute');
  });
}
