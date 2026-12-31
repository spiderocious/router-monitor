import 'package:flutter_test/flutter_test.dart';
import 'package:mifi_battery/src/status.dart';

void main() {
  setUp(() {
    // Tests that care set this explicitly; reset to the default each time.
    Status.chargeSource = ChargeSource.charging;
  });

  group('Status.parse — normal readings', () {
    test('the real baseline sample parses', () {
      // Captured live from the device (not charging, 80%).
      const body = '''
{"pc_valid":"0","wifi_clients_num":"5","run_seconds":"7042",
"battery_connect":"1","battery_charging":"0","battery_charge":"0",
"battery_percent":"80","signal_quality":"4","login_status":"0"}''';
      final s = Status.parse(body);
      expect(s.percent, 80);
      expect(s.charging, isFalse);
      expect(s.connected, isTrue);
    });

    test('charging reading (battery_charging = 1)', () {
      const body =
          '{"battery_connect":"1","battery_charging":"1","battery_charge":"0","battery_percent":"42"}';
      final s = Status.parse(body);
      expect(s.percent, 42);
      expect(s.charging, isTrue);
      expect(s.connected, isTrue);
    });

    test('0% and 100% are valid boundaries', () {
      expect(
        Status.parse('{"battery_percent":"0","battery_charging":"0","battery_connect":"1"}').percent,
        0,
      );
      expect(
        Status.parse('{"battery_percent":"100","battery_charging":"1","battery_connect":"1"}').percent,
        100,
      );
    });

    test('battery not connected', () {
      const body =
          '{"battery_connect":"0","battery_charging":"0","battery_percent":"0"}';
      final s = Status.parse(body);
      expect(s.connected, isFalse);
    });

    test('tolerates whitespace and extra fields', () {
      const body = '   \n { "x":"y", "battery_percent":" 55 ",'
          '"battery_charging":"0","battery_connect":"1" } ';
      expect(Status.parse(body).percent, 55);
    });
  });

  group('Status.parse — charge-source fallback', () {
    test('when source is battery_charge, non-zero means charging', () {
      Status.chargeSource = ChargeSource.charge;
      const body =
          '{"battery_connect":"1","battery_charging":"0","battery_charge":"3","battery_percent":"70"}';
      expect(Status.parse(body).charging, isTrue);
    });

    test('when source is battery_charge, zero means not charging', () {
      Status.chargeSource = ChargeSource.charge;
      const body =
          '{"battery_connect":"1","battery_charging":"0","battery_charge":"0","battery_percent":"70"}';
      expect(Status.parse(body).charging, isFalse);
    });
  });

  group('Status.parse — HTML / garbage / out of range all throw', () {
    test('HTML login page', () {
      const html = '<!DOCTYPE html><html><body>Please log in</body></html>';
      expect(() => Status.parse(html), throwsA(isA<StatusParseException>()));
    });

    test('empty string', () {
      expect(() => Status.parse(''), throwsA(isA<StatusParseException>()));
    });

    test('plain garbage', () {
      expect(() => Status.parse('not json at all'),
          throwsA(isA<StatusParseException>()));
    });

    test('truncated / invalid JSON', () {
      expect(() => Status.parse('{"battery_percent":"80"'),
          throwsA(isA<StatusParseException>()));
    });

    test('JSON array instead of object', () {
      expect(() => Status.parse('[1,2,3]'),
          throwsA(isA<StatusParseException>()));
    });

    test('missing battery_percent', () {
      expect(() => Status.parse('{"battery_charging":"0"}'),
          throwsA(isA<StatusParseException>()));
    });

    test('non-numeric percent', () {
      expect(
          () => Status.parse('{"battery_percent":"abc","battery_charging":"0"}'),
          throwsA(isA<StatusParseException>()));
    });

    test('percent above 100 out of range', () {
      expect(
          () => Status.parse('{"battery_percent":"150","battery_charging":"0"}'),
          throwsA(isA<StatusParseException>()));
    });

    test('negative percent out of range', () {
      expect(
          () => Status.parse('{"battery_percent":"-5","battery_charging":"0"}'),
          throwsA(isA<StatusParseException>()));
    });
  });
}
