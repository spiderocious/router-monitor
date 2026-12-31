import 'reading_log.dart';

/// A battery forecast computed from recent history.
class Forecast {
  /// Signed rate in percent per hour. Negative = draining, positive = charging.
  final double ratePerHour;

  /// Whether we're charging (positive trend) or discharging.
  final bool charging;

  /// Estimated time until the target (0% when draining, 100% when charging).
  /// Null if we can't project (flat/again­st-trend or too little data).
  final Duration? timeToTarget;

  /// The percent the projection is heading toward (0 or 100).
  final int targetPercent;

  /// Confidence 0..1 from how much/consistent the recent data is. Low means
  /// "take this with a grain of salt" — surfaced in the UI.
  final double confidence;

  /// Enough data to say anything at all.
  final bool hasEstimate;

  const Forecast({
    required this.ratePerHour,
    required this.charging,
    required this.timeToTarget,
    required this.targetPercent,
    required this.confidence,
    required this.hasEstimate,
  });

  static const Forecast none = Forecast(
    ratePerHour: 0,
    charging: false,
    timeToTarget: null,
    targetPercent: 0,
    confidence: 0,
    hasEstimate: false,
  );

  /// A projected (ts, percent) point extending the current trend to the
  /// target, for drawing the dotted line. Null when there's no estimate.
  ProjectionPoint? projectionEndpoint(int fromTs, int fromPercent) {
    if (!hasEstimate || timeToTarget == null) return null;
    return ProjectionPoint(
      ts: fromTs + timeToTarget!.inMilliseconds,
      percent: targetPercent.toDouble(),
    );
  }
}

class ProjectionPoint {
  final int ts;
  final double percent;
  const ProjectionPoint({required this.ts, required this.percent});
}

/// Pure forecasting from a list of readings (oldest first).
///
/// Uses a least-squares linear fit of percent-vs-time over the recent window,
/// restricted to the current charge/discharge segment (we don't mix a draining
/// stretch with a charging one). The slope is the rate; extrapolating to 0/100
/// gives time-to-target. Confidence blends sample count, time span, and fit
/// quality (R²).
class Forecaster {
  /// Only look at roughly the last [window] of history for the rate.
  static const Duration window = Duration(hours: 2);

  /// Need at least this many points and this much span to say anything.
  static const int minPoints = 4;
  static const Duration minSpan = Duration(minutes: 10);

  static Forecast fromReadings(List<Reading> readings) {
    // Keep only reachable points (a gap shouldn't skew the slope).
    final ok = readings.where((r) => r.reachable).toList();
    if (ok.length < minPoints) return Forecast.none;

    final latest = ok.last;
    // Restrict to the current segment: walk back while charging-state matches
    // the latest reading, so we fit one continuous trend.
    final seg = <Reading>[];
    for (var i = ok.length - 1; i >= 0; i--) {
      if (ok[i].charging != latest.charging) break;
      seg.add(ok[i]);
    }
    seg.sort((a, b) => a.ts.compareTo(b.ts));

    // Trim the segment to the recent window.
    final cutoff = latest.ts - window.inMilliseconds;
    final recent = seg.where((r) => r.ts >= cutoff).toList();
    if (recent.length < minPoints) return Forecast.none;

    final spanMs = recent.last.ts - recent.first.ts;
    if (spanMs < minSpan.inMilliseconds) return Forecast.none;

    final fit = _linearFit(recent);
    // slope is percent per millisecond; convert to percent/hour.
    final ratePerHour = fit.slope * 3600000.0;
    final charging = latest.charging;

    // Target & sanity: draining should trend down, charging up. If the trend
    // goes the "wrong" way (e.g. plugged but still dropping), we can't give an
    // honest ETA.
    final target = charging ? 100 : 0;
    Duration? tt;
    final headingRight = charging ? ratePerHour > 0.05 : ratePerHour < -0.05;
    if (headingRight) {
      final remaining = target - latest.percent; // signed
      final hours = remaining / ratePerHour; // both signed -> positive
      if (hours > 0 && hours.isFinite) {
        tt = Duration(milliseconds: (hours * 3600000).round());
      }
    }

    // Confidence: more points, longer span, better R² = higher.
    final spanFactor = (spanMs / window.inMilliseconds).clamp(0.0, 1.0);
    final countFactor = (recent.length / 24.0).clamp(0.0, 1.0);
    final confidence = (fit.r2 * 0.5 + spanFactor * 0.3 + countFactor * 0.2)
        .clamp(0.0, 1.0);

    return Forecast(
      ratePerHour: ratePerHour,
      charging: charging,
      timeToTarget: tt,
      targetPercent: target,
      confidence: confidence,
      hasEstimate: tt != null,
    );
  }

  static _Fit _linearFit(List<Reading> pts) {
    // Normalise x to the first ts to keep numbers small.
    final x0 = pts.first.ts.toDouble();
    final n = pts.length;
    double sx = 0, sy = 0, sxx = 0, sxy = 0;
    for (final p in pts) {
      final x = p.ts.toDouble() - x0;
      final y = p.percent.toDouble();
      sx += x;
      sy += y;
      sxx += x * x;
      sxy += x * y;
    }
    final denom = (n * sxx - sx * sx);
    if (denom == 0) return const _Fit(slope: 0, intercept: 0, r2: 0);
    final slope = (n * sxy - sx * sy) / denom;
    final intercept = (sy - slope * sx) / n;

    // R².
    final meanY = sy / n;
    double ssTot = 0, ssRes = 0;
    for (final p in pts) {
      final x = p.ts.toDouble() - x0;
      final y = p.percent.toDouble();
      final pred = slope * x + intercept;
      ssTot += (y - meanY) * (y - meanY);
      ssRes += (y - pred) * (y - pred);
    }
    final r2 = ssTot == 0 ? 0.0 : (1 - ssRes / ssTot).clamp(0.0, 1.0);
    return _Fit(slope: slope, intercept: intercept, r2: r2);
  }
}

class _Fit {
  final double slope; // percent per ms
  final double intercept;
  final double r2;
  const _Fit({required this.slope, required this.intercept, required this.r2});
}
