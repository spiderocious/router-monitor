import 'package:flutter_test/flutter_test.dart';
import 'package:mifi_battery/src/forecast.dart';
import 'package:mifi_battery/src/reading_log.dart';

/// Build a series of readings at [stepMin]-minute spacing, starting [startPct]
/// and changing by [deltaPerStep] each step.
List<Reading> series({
  required int startPct,
  required double deltaPerStep,
  required int count,
  required bool charging,
  int stepMin = 5,
  bool reachable = true,
  int startTs = 0,
}) {
  final out = <Reading>[];
  var pct = startPct.toDouble();
  var ts = startTs;
  for (var i = 0; i < count; i++) {
    out.add(Reading(
      ts: ts,
      percent: pct.round().clamp(0, 100),
      charging: charging,
      reachable: reachable,
    ));
    pct += deltaPerStep;
    ts += stepMin * 60 * 1000;
  }
  return out;
}

void main() {
  group('Forecaster', () {
    test('too few points -> no estimate', () {
      final r = series(
          startPct: 80, deltaPerStep: -1, count: 2, charging: false);
      expect(Forecaster.fromReadings(r).hasEstimate, isFalse);
    });

    test('steady discharge gives a time-to-empty', () {
      // 100% dropping 1%/5min = 12%/hr; from the last point.
      final r = series(
          startPct: 100, deltaPerStep: -1, count: 20, charging: false);
      final f = Forecaster.fromReadings(r);
      expect(f.hasEstimate, isTrue);
      expect(f.charging, isFalse);
      expect(f.targetPercent, 0);
      expect(f.ratePerHour, lessThan(0));
      // ~12%/hr drain; last reading ~81%, so ~6-7h left. Just assert sane.
      expect(f.timeToTarget!.inMinutes, greaterThan(60));
      expect(f.timeToTarget!.inHours, lessThan(24));
    });

    test('rate magnitude is about right', () {
      // 2% per 5 min = 24%/hr drain.
      final r = series(
          startPct: 90, deltaPerStep: -2, count: 15, charging: false);
      final f = Forecaster.fromReadings(r);
      expect(f.ratePerHour, closeTo(-24, 3));
    });

    test('charging gives time-to-full toward 100', () {
      final r = series(
          startPct: 40, deltaPerStep: 2, count: 15, charging: true);
      final f = Forecaster.fromReadings(r);
      expect(f.hasEstimate, isTrue);
      expect(f.charging, isTrue);
      expect(f.targetPercent, 100);
      expect(f.ratePerHour, greaterThan(0));
    });

    test('flat battery -> no honest ETA', () {
      final r = series(
          startPct: 75, deltaPerStep: 0, count: 20, charging: false);
      final f = Forecaster.fromReadings(r);
      expect(f.hasEstimate, isFalse);
    });

    test('only fits the current segment (ignores an older charge run)', () {
      // First a charging run, then a discharging run; forecast should reflect
      // the latest (discharging) segment only.
      final charge = series(
          startPct: 50, deltaPerStep: 3, count: 10, charging: true, startTs: 0);
      final dischargeStart = charge.last.ts + 5 * 60 * 1000;
      final discharge = series(
          startPct: 80,
          deltaPerStep: -2,
          count: 12,
          charging: false,
          startTs: dischargeStart);
      final f = Forecaster.fromReadings([...charge, ...discharge]);
      expect(f.charging, isFalse);
      expect(f.ratePerHour, lessThan(0));
      expect(f.targetPercent, 0);
    });

    test('projection endpoint lands on the target percent', () {
      final r = series(
          startPct: 60, deltaPerStep: -2, count: 15, charging: false);
      final f = Forecaster.fromReadings(r);
      final last = r.last;
      final proj = f.projectionEndpoint(last.ts, last.percent);
      expect(proj, isNotNull);
      expect(proj!.percent, 0);
      expect(proj.ts, greaterThan(last.ts));
    });

    test('unreachable points are ignored in the fit', () {
      final good = series(
          startPct: 90, deltaPerStep: -2, count: 12, charging: false);
      // Inject some unreachable junk rows (percent carried, reachable=false).
      final withGaps = <Reading>[];
      for (var i = 0; i < good.length; i++) {
        withGaps.add(good[i]);
        if (i % 3 == 0) {
          withGaps.add(Reading(
              ts: good[i].ts + 1000,
              percent: 5,
              charging: false,
              reachable: false));
        }
      }
      final f = Forecaster.fromReadings(withGaps);
      expect(f.hasEstimate, isTrue);
      expect(f.ratePerHour, closeTo(-24, 4));
    });
  });
}
