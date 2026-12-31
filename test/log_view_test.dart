import 'package:flutter_test/flutter_test.dart';
import 'package:mifi_battery/src/log_view.dart';
import 'package:mifi_battery/src/reading_log.dart';

/// Readings are stored newest-first. Helper builds them from a chronological
/// (oldest-first) list of (minute, percent) then reverses to newest-first.
List<Reading> stored(List<(int, int)> chronoMinPct, {bool charging = false}) {
  final chrono = chronoMinPct
      .map((e) => Reading(
            ts: e.$1 * 60 * 1000,
            percent: e.$2,
            charging: charging,
            reachable: true,
          ))
      .toList();
  return chrono.reversed.toList(); // newest-first
}

void main() {
  group('collapseSamePercent — the user example', () {
    test('keeps the first row of each same-% run, across days', () {
      // Oldest-first: 50,50,60,60,70,70  (today) ... plus an earlier 50,50,60,60
      final rows = stored([
        (0, 50), (1, 50), (10, 60), (11, 60), (20, 70), (30, 70),
      ]);
      final out = LogView.collapseSamePercent(rows);
      // Expect one row per run, earliest of each: 50@0, 60@10, 70@20
      final chrono = out.reversed.toList();
      expect(chrono.map((r) => r.percent).toList(), [50, 60, 70]);
      expect(chrono.map((r) => r.ts ~/ 60000).toList(), [0, 10, 20]);
    });

    test('a later run of a percentage seen before is still kept', () {
      // 50,60,50 -> all three (the second 50 is a new run after 60)
      final rows = stored([(0, 50), (10, 60), (20, 50)]);
      final out = LogView.collapseSamePercent(rows).reversed.toList();
      expect(out.map((r) => r.percent).toList(), [50, 60, 50]);
    });

    test('empty stays empty; single stays single', () {
      expect(LogView.collapseSamePercent([]), isEmpty);
      final one = stored([(0, 42)]);
      expect(LogView.collapseSamePercent(one).length, 1);
    });

    test('output is newest-first (matches input ordering)', () {
      final rows = stored([(0, 50), (1, 50), (10, 60)]);
      final out = LogView.collapseSamePercent(rows);
      expect(out.first.ts, greaterThan(out.last.ts)); // newest first
    });
  });

  group('filter', () {
    final rows = stored([(0, 50), (600, 60), (1200, 80)]);

    test('empty query returns all', () {
      expect(LogView.filter(rows, '   ').length, 3);
    });

    test('matches on percentage text', () {
      final r = LogView.filter(rows, '60');
      expect(r.length, 1);
      expect(r.first.percent, 60);
    });

    test('matches on charging state words', () {
      expect(LogView.filter(rows, 'battery').length, 3);
      expect(LogView.filter(rows, 'charging').length, 0);
    });

    test('is case-insensitive', () {
      final charging = stored([(0, 90)], charging: true);
      expect(LogView.filter(charging, 'CHARGING').length, 1);
    });
  });

  group('apply (collapse then filter)', () {
    test('unique on, then filter the collapsed set', () {
      final rows = stored([(0, 50), (1, 50), (10, 60), (11, 60), (20, 80)]);
      final out = LogView.apply(rows: rows, uniquePercent: true, query: '60');
      expect(out.length, 1);
      expect(out.first.percent, 60);
    });

    test('unique off keeps repeats', () {
      final rows = stored([(0, 50), (1, 50)]);
      final out = LogView.apply(rows: rows, uniquePercent: false, query: '');
      expect(out.length, 2);
    });
  });

  group('toCsv', () {
    test('has header and one row per reading, newest-first preserved', () {
      final rows = stored([(0, 50), (600, 60)]); // newest-first: 60 then 50
      final csv = LogView.toCsv(rows);
      final lines = csv.trim().split('\n');
      expect(lines.first, 'date,percent,charging,reachable');
      expect(lines.length, 3); // header + 2
      expect(lines[1], contains(',60,'));
      expect(lines[2], contains(',50,'));
    });

    test('encodes charging/reachable as yes/no', () {
      final rows = stored([(0, 100)], charging: true);
      final csv = LogView.toCsv(rows);
      expect(csv, contains(',100,yes,yes'));
    });
  });
}
