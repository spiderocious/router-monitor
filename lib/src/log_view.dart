import 'package:intl/intl.dart';

import 'reading_log.dart';

/// Pure transforms for the Logs tab: collapse repeated percentages, filter by a
/// typed query, and export to CSV. Kept out of the widget so it can be tested.
class LogView {
  LogView._();

  /// Collapse consecutive runs of the SAME percentage, keeping the FIRST row of
  /// each run. A run breaks whenever the percentage differs from the row
  /// immediately before it (in the given order). This works across days because
  /// it only compares each row to its predecessor.
  ///
  /// Input is expected newest-first (as stored). We compare each row to the one
  /// before it in that same order, so for a newest-first list we keep the newest
  /// row of each contiguous same-% block — which, read top-to-bottom, is the
  /// first time that block appears as you scroll down from "now". To match the
  /// user's example (earliest of each run when read oldest->newest), we collapse
  /// on the chronological order and keep the earliest.
  static List<Reading> collapseSamePercent(List<Reading> rowsNewestFirst) {
    if (rowsNewestFirst.isEmpty) return const [];
    // Work chronologically so "first of each run" = earliest reaching that %.
    final chrono = rowsNewestFirst.reversed.toList();
    final out = <Reading>[];
    int? prev;
    for (final r in chrono) {
      if (prev == null || r.percent != prev) {
        out.add(r);
        prev = r.percent;
      }
    }
    // Return newest-first again for display.
    return out.reversed.toList();
  }

  /// Filter by a free-text query. Matches against the formatted date/time and
  /// the percentage (as text, with and without '%'). Empty query = all rows.
  /// Case-insensitive, trimmed.
  static List<Reading> filter(List<Reading> rows, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return rows;
    return rows.where((r) {
      final date = _fullDate(r.time).toLowerCase();
      final pct = r.percent.toString();
      final charging = r.charging ? 'charging' : 'on battery';
      final reach = r.reachable ? 'reachable live' : 'unreachable offline gap';
      final hay = '$date $pct% $charging $reach';
      return hay.contains(q);
    }).toList();
  }

  /// Apply the Logs-tab controls in the right order: collapse first (so the
  /// filter runs over the collapsed set), then filter.
  static List<Reading> apply({
    required List<Reading> rows,
    required bool uniquePercent,
    required String query,
  }) {
    var out = rows;
    if (uniquePercent) out = collapseSamePercent(out);
    out = filter(out, query);
    return out;
  }

  /// CSV of the given rows (whatever's currently shown — filtered/collapsed or
  /// all). Header + one row each. Newest-first order is preserved.
  static String toCsv(List<Reading> rows) {
    final b = StringBuffer('date,percent,charging,reachable\n');
    for (final r in rows) {
      b.writeln('${_csvDate(r.time)},${r.percent},'
          '${r.charging ? 'yes' : 'no'},${r.reachable ? 'yes' : 'no'}');
    }
    return b.toString();
  }

  static String _fullDate(DateTime t) =>
      DateFormat('d MMM yyyy, HH:mm:ss').format(t);
  static String _csvDate(DateTime t) =>
      DateFormat('yyyy-MM-dd HH:mm:ss').format(t);
}
