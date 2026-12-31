import 'dart:convert';

/// A parsed, trustworthy battery reading from the MiFi.
///
/// Construction only succeeds for a well-formed JSON body with an in-range
/// percentage. Anything else (HTML login page, garbage, missing/out-of-range
/// fields) throws [StatusParseException] — the caller then treats the fetch as
/// failed and must NOT alert on it.
class Status {
  /// 0..100
  final int percent;

  /// True when the pack reports it is actively charging.
  final bool charging;

  /// True when a battery is present / connected.
  final bool connected;

  const Status({
    required this.percent,
    required this.charging,
    required this.connected,
  });

  /// Which raw field decides "charging".
  ///
  /// On the real device `battery_charging` was only ever observed as "0". If we
  /// confirm it never flips, set this to [ChargeSource.charge] so we read
  /// `battery_charge` instead. Kept here as one switch so the whole app changes
  /// behaviour together, and so the unit tests pin the decision.
  static ChargeSource chargeSource = ChargeSource.charging;

  /// Parse a raw HTTP body. Throws [StatusParseException] on anything unusable.
  factory Status.parse(String body) {
    final trimmed = body.trimLeft();
    // Reject an HTML login/error page up front — a JSON object starts with '{'.
    if (!trimmed.startsWith('{')) {
      throw const StatusParseException('response is not a JSON object');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException catch (e) {
      throw StatusParseException('invalid JSON: ${e.message}');
    }
    if (decoded is! Map) {
      throw const StatusParseException('JSON root is not an object');
    }

    final percent = _requireInt(decoded, 'battery_percent');
    if (percent < 0 || percent > 100) {
      throw StatusParseException('battery_percent out of range: $percent');
    }

    final connected = _flag(decoded, 'battery_connect');

    final bool charging;
    switch (chargeSource) {
      case ChargeSource.charging:
        charging = _flag(decoded, 'battery_charging');
      case ChargeSource.charge:
        // Fallback: treat any non-zero battery_charge as "charging".
        charging = _intOr(decoded, 'battery_charge', 0) != 0;
    }

    return Status(percent: percent, charging: charging, connected: connected);
  }

  /// All values arrive as strings; be liberal about "1"/"true" for flags.
  static bool _flag(Map m, String key) {
    final v = m[key];
    if (v == null) return false;
    final s = v.toString().trim().toLowerCase();
    return s == '1' || s == 'true' || s == 'yes';
  }

  static int _requireInt(Map m, String key) {
    final v = m[key];
    if (v == null) {
      throw StatusParseException('missing field: $key');
    }
    final parsed = int.tryParse(v.toString().trim());
    if (parsed == null) {
      throw StatusParseException('field $key is not an int: $v');
    }
    return parsed;
  }

  static int _intOr(Map m, String key, int fallback) {
    final v = m[key];
    if (v == null) return fallback;
    return int.tryParse(v.toString().trim()) ?? fallback;
  }

  @override
  String toString() =>
      'Status(percent: $percent, charging: $charging, connected: $connected)';

  @override
  bool operator ==(Object other) =>
      other is Status &&
      other.percent == percent &&
      other.charging == charging &&
      other.connected == connected;

  @override
  int get hashCode => Object.hash(percent, charging, connected);
}

enum ChargeSource { charging, charge }

class StatusParseException implements Exception {
  final String message;
  const StatusParseException(this.message);
  @override
  String toString() => 'StatusParseException: $message';
}
