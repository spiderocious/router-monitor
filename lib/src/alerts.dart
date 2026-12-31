import 'constants.dart';
import 'status.dart';

/// Which alerts a single evaluation decided to fire.
class AlertDecision {
  final bool fireLow;
  final bool fireFull;
  const AlertDecision({this.fireLow = false, this.fireFull = false});

  bool get any => fireLow || fireFull;

  @override
  String toString() => 'AlertDecision(low: $fireLow, full: $fireFull)';
}

/// The two "armed" flags that must survive a process/device restart.
///
/// "Armed" means: ready to fire. After firing, an alert disarms and only
/// re-arms when its re-arm condition is met, so each alert fires at most once
/// per discharge / per charge.
class AlertState {
  bool lowArmed;
  bool fullArmed;

  AlertState({this.lowArmed = true, this.fullArmed = true});

  AlertState copy() => AlertState(lowArmed: lowArmed, fullArmed: fullArmed);

  @override
  bool operator ==(Object other) =>
      other is AlertState &&
      other.lowArmed == lowArmed &&
      other.fullArmed == fullArmed;

  @override
  int get hashCode => Object.hash(lowArmed, fullArmed);

  @override
  String toString() => 'AlertState(lowArmed: $lowArmed, fullArmed: $fullArmed)';
}

/// Pure evaluator for the low / full battery alerts.
///
/// Call [evaluate] with each *successful* reading. A failed or stale read must
/// never reach here (pass `null` and nothing fires, state is untouched).
///
/// Rules (thresholds live in [Config], mirrored in Kotlin's MifiLogic):
///   LOW  — fire when percent <= lowThreshold AND not charging.
///          Re-arm when charging OR percent > lowRearmAbove.
///   FULL — fire when percent >= fullThreshold AND charging.
///          Re-arm when NOT charging OR percent < fullRearmBelow.
class AlertEvaluator {
  /// Evaluates one reading against the current [state], mutating [state] in
  /// place and returning what to fire. A null reading (failed/stale fetch)
  /// is a no-op: it never fires and never changes the armed flags.
  static AlertDecision evaluate(Status? reading, AlertState state) {
    if (reading == null) {
      return const AlertDecision();
    }

    final p = reading.percent;
    final charging = reading.charging;

    // --- Re-arm first, so a reading that both re-arms and re-fires can't be
    //     swallowed. (In practice the fire and re-arm conditions are mutually
    //     exclusive for a given reading, but ordering this way is safe either
    //     way.)
    if (!state.lowArmed && (charging || p > Config.lowRearmAbove)) {
      state.lowArmed = true;
    }
    if (!state.fullArmed && (!charging || p < Config.fullRearmBelow)) {
      state.fullArmed = true;
    }

    bool fireLow = false;
    bool fireFull = false;

    if (state.lowArmed && !charging && p <= Config.lowThreshold) {
      fireLow = true;
      state.lowArmed = false;
    }

    if (state.fullArmed && charging && p >= Config.fullThreshold) {
      fireFull = true;
      state.fullArmed = false;
    }

    return AlertDecision(fireLow: fireLow, fireFull: fireFull);
  }
}
