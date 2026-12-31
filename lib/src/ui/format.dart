import 'package:intl/intl.dart';

String fmtClock(DateTime t) => DateFormat('HH:mm:ss').format(t);
String fmtDayTime(DateTime t) => DateFormat('d MMM, HH:mm').format(t);
String fmtFull(DateTime t) => DateFormat('d MMM yyyy, HH:mm:ss').format(t);

/// "2h 15m", "45m", "3d 4h" — compact and honest.
String fmtDuration(Duration d) {
  if (d.inMinutes < 1) return 'under a minute';
  final days = d.inDays;
  final hours = d.inHours % 24;
  final mins = d.inMinutes % 60;
  final parts = <String>[];
  if (days > 0) parts.add('${days}d');
  if (hours > 0) parts.add('${hours}h');
  if (mins > 0 && days == 0) parts.add('${mins}m');
  return parts.isEmpty ? 'under a minute' : parts.join(' ');
}

/// "-3.2%/hr" or "+8.1%/hr".
String fmtRate(double perHour) {
  final sign = perHour >= 0 ? '+' : '';
  return '$sign${perHour.toStringAsFixed(1)}%/hr';
}
