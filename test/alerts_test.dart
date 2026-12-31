import 'package:flutter_test/flutter_test.dart';
import 'package:mifi_battery/src/alerts.dart';
import 'package:mifi_battery/src/status.dart';

Status reading(int percent, {required bool charging, bool connected = true}) =>
    Status(percent: percent, charging: charging, connected: connected);

void main() {
  group('LOW alert', () {
    test('fires once at or below 20% while not charging', () {
      final state = AlertState();
      final d = AlertEvaluator.evaluate(reading(20, charging: false), state);
      expect(d.fireLow, isTrue);
      expect(state.lowArmed, isFalse, reason: 'disarms after firing');
    });

    test('does not fire above threshold', () {
      final state = AlertState();
      final d = AlertEvaluator.evaluate(reading(21, charging: false), state);
      expect(d.fireLow, isFalse);
      expect(state.lowArmed, isTrue);
    });

    test('does not fire when low but charging', () {
      final state = AlertState();
      final d = AlertEvaluator.evaluate(reading(10, charging: true), state);
      expect(d.fireLow, isFalse);
    });

    test('fires only once across repeated low readings', () {
      final state = AlertState();
      expect(AlertEvaluator.evaluate(reading(15, charging: false), state).fireLow,
          isTrue);
      expect(AlertEvaluator.evaluate(reading(12, charging: false), state).fireLow,
          isFalse);
      expect(AlertEvaluator.evaluate(reading(8, charging: false), state).fireLow,
          isFalse);
    });

    test('re-arms when it starts charging, then can fire again', () {
      final state = AlertState();
      expect(AlertEvaluator.evaluate(reading(15, charging: false), state).fireLow,
          isTrue);
      // Plug in — still low, but charging re-arms low.
      AlertEvaluator.evaluate(reading(16, charging: true), state);
      expect(state.lowArmed, isTrue);
      // Unplug and drop again -> fires again.
      expect(AlertEvaluator.evaluate(reading(14, charging: false), state).fireLow,
          isTrue);
    });

    test('re-arms when it rises above 25%', () {
      final state = AlertState();
      expect(AlertEvaluator.evaluate(reading(18, charging: false), state).fireLow,
          isTrue);
      // Rises to 26 (> lowRearmAbove 25) while still not charging.
      AlertEvaluator.evaluate(reading(26, charging: false), state);
      expect(state.lowArmed, isTrue);
      expect(AlertEvaluator.evaluate(reading(19, charging: false), state).fireLow,
          isTrue);
    });

    test('does NOT re-arm at exactly 25% (needs > 25)', () {
      final state = AlertState();
      AlertEvaluator.evaluate(reading(18, charging: false), state); // fires, disarm
      AlertEvaluator.evaluate(reading(25, charging: false), state); // not > 25
      expect(state.lowArmed, isFalse);
    });
  });

  group('FULL alert', () {
    test('fires once at 100% while charging', () {
      final state = AlertState();
      final d = AlertEvaluator.evaluate(reading(100, charging: true), state);
      expect(d.fireFull, isTrue);
      expect(state.fullArmed, isFalse);
    });

    test('does not fire at 100% when not charging', () {
      final state = AlertState();
      expect(AlertEvaluator.evaluate(reading(100, charging: false), state).fireFull,
          isFalse);
    });

    test('does not fire below 100%', () {
      final state = AlertState();
      expect(AlertEvaluator.evaluate(reading(99, charging: true), state).fireFull,
          isFalse);
    });

    test('fires only once while it stays full and plugged', () {
      final state = AlertState();
      expect(AlertEvaluator.evaluate(reading(100, charging: true), state).fireFull,
          isTrue);
      expect(AlertEvaluator.evaluate(reading(100, charging: true), state).fireFull,
          isFalse);
    });

    test('re-arms when unplugged, then can fire again', () {
      final state = AlertState();
      expect(AlertEvaluator.evaluate(reading(100, charging: true), state).fireFull,
          isTrue);
      AlertEvaluator.evaluate(reading(100, charging: false), state); // unplug
      expect(state.fullArmed, isTrue);
      expect(AlertEvaluator.evaluate(reading(100, charging: true), state).fireFull,
          isTrue);
    });

    test('re-arms when it drops below 95%', () {
      final state = AlertState();
      expect(AlertEvaluator.evaluate(reading(100, charging: true), state).fireFull,
          isTrue);
      AlertEvaluator.evaluate(reading(94, charging: true), state); // < 95
      expect(state.fullArmed, isTrue);
    });

    test('does NOT re-arm at exactly 95% while charging (needs < 95)', () {
      final state = AlertState();
      AlertEvaluator.evaluate(reading(100, charging: true), state); // fire, disarm
      AlertEvaluator.evaluate(reading(95, charging: true), state); // not < 95
      expect(state.fullArmed, isFalse);
    });
  });

  group('failed / stale reads never alert', () {
    test('null reading fires nothing and leaves state untouched', () {
      final state = AlertState(lowArmed: true, fullArmed: true);
      final d = AlertEvaluator.evaluate(null, state);
      expect(d.any, isFalse);
      expect(state, AlertState(lowArmed: true, fullArmed: true));
    });

    test('null reading cannot re-arm either', () {
      final state = AlertState(lowArmed: false, fullArmed: false);
      AlertEvaluator.evaluate(null, state);
      expect(state.lowArmed, isFalse);
      expect(state.fullArmed, isFalse);
    });
  });

  group('persistence shape', () {
    test('AlertState round-trips its flags', () {
      final s = AlertState(lowArmed: false, fullArmed: true);
      final c = s.copy();
      expect(c, s);
      c.lowArmed = true;
      expect(c, isNot(s));
    });
  });
}
