import 'package:flutter/services.dart';

import 'constants.dart';
import 'status.dart';

/// Result of a fetch attempt: either a good [Status], or a failure with a
/// human-readable reason. Never throws to the caller.
class FetchResult {
  final Status? status;
  final String? error;
  const FetchResult.ok(Status this.status) : error = null;
  const FetchResult.fail(String this.error) : status = null;

  bool get reachable => status != null;
}

/// Talks to the MiFi.
///
/// The actual socket work happens in native Kotlin (`MifiFetcher.kt`), which
/// binds the request to the Wi-Fi [Network]. That is the only way to guarantee
/// the GET reaches 192.168.0.1 on Wi-Fi even when mobile data or a VPN is the
/// default route. Dart just invokes the channel and parses the body.
class MifiClient {
  static const MethodChannel _ch = MethodChannel('mifi_battery/net');

  /// Fetch + parse one reading, binding to Wi-Fi. Returns a [FetchResult];
  /// a failed fetch or an unparseable body both come back as `.fail`.
  static Future<FetchResult> fetch() async {
    final url = Config.statusUrl(DateTime.now().millisecondsSinceEpoch);
    try {
      final body = await _ch.invokeMethod<String>('fetch', {
        'url': url,
        'timeoutMs': Config.fetchTimeout.inMilliseconds,
      });
      if (body == null || body.isEmpty) {
        return const FetchResult.fail('empty response');
      }
      try {
        return FetchResult.ok(Status.parse(body));
      } on StatusParseException catch (e) {
        return FetchResult.fail('bad response: ${e.message}');
      }
    } on PlatformException catch (e) {
      // Native reports "no Wi-Fi network", timeouts, connection refused, etc.
      return FetchResult.fail(e.message ?? e.code);
    } on MissingPluginException {
      return const FetchResult.fail('native fetch unavailable');
    }
  }
}
