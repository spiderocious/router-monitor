import 'dart:async';

import 'package:flutter/material.dart';

import '../constants.dart';
import '../notifications.dart';
import '../refresh_service.dart';
import '../store.dart';
import 'format.dart';
import 'theme.dart';

/// The live readout. Polls every 5 s while visible; tap-to-refresh.
class NowScreen extends StatefulWidget {
  const NowScreen({super.key});
  @override
  State<NowScreen> createState() => _NowScreenState();
}

class _NowScreenState extends State<NowScreen>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin {
  Snapshot _snap = Snapshot.empty;
  String? _error;
  bool _refreshing = false;
  Timer? _poll;
  bool? _notifsEnabled;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final snap = await Store.load();
    if (mounted) setState(() => _snap = snap);
    if (!await Notifications.areEnabled()) {
      await Notifications.requestPermission();
    }
    final enabled = await Notifications.areEnabled();
    if (mounted) setState(() => _notifsEnabled = enabled);
    _startPolling();
    _refresh();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(Config.foregroundPoll, (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      _refresh();
    } else {
      _poll?.cancel();
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final o = await RefreshService.refreshOnce();
      if (!mounted) return;
      setState(() {
        _snap = o.snapshot;
        _error = o.error;
      });
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = _snap;
    final color = AppColors.level(s.percent, s.charging, reachable: s.reachable);

    return RefreshIndicator(
      color: AppColors.teal,
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('MiFi battery',
                  style: TextStyle(
                      color: AppColors.graphite,
                      fontSize: 15,
                      fontWeight: FontWeight.w500)),
              _ReachabilityPill(reachable: s.reachable),
            ],
          ),
          const SizedBox(height: 28),
          _BatteryHero(snap: s, color: color),
          const SizedBox(height: 32),
          _StateLine(snap: s, color: color),
          const SizedBox(height: 24),
          const Divider(height: 1, color: AppColors.hairline),
          const SizedBox(height: 16),
          _MetaRow(
            label: 'Last reading',
            value: s.lastOk == null ? '—' : fmtClock(s.lastOk!),
          ),
          _MetaRow(
            label: 'Battery present',
            value: !s.hasReading ? '—' : (s.connected ? 'Yes' : 'No'),
          ),
          if (!s.reachable && _error != null)
            _MetaRow(label: 'Status', value: _error!, valueColor: AppColors.red),
          if (_notifsEnabled == false) ...[
            const SizedBox(height: 20),
            _NotifBanner(onTap: () => Notifications.requestPermission()),
          ],
          const SizedBox(height: 28),
          Center(
            child: Text(
              'Updates every ${Config.foregroundPoll.inSeconds}s here · '
              'every ${Config.backgroundPeriod.inMinutes} min in the background',
              style: TextStyle(color: AppColors.graphite, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// The hero: a big battery glyph with a state-coloured fill + the percentage.
class _BatteryHero extends StatelessWidget {
  final Snapshot snap;
  final Color color;
  const _BatteryHero({required this.snap, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _BatteryGlyph(
          percent: snap.hasReading ? snap.percent : 0,
          color: color,
          charging: snap.charging,
          dim: !snap.reachable,
        ),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                textBaseline: TextBaseline.alphabetic,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                children: [
                  Text(
                    snap.hasReading ? '${snap.percent}' : '—',
                    style: TextStyle(
                      fontSize: 76,
                      height: 0.95,
                      fontWeight: FontWeight.w700,
                      color: color,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                  if (snap.hasReading)
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 10),
                      child: Text('%',
                          style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w600,
                              color: color.withValues(alpha: 0.7))),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A vertical battery drawn with CustomPaint, filled to [percent].
class _BatteryGlyph extends StatelessWidget {
  final int percent;
  final Color color;
  final bool charging;
  final bool dim;
  const _BatteryGlyph(
      {required this.percent,
      required this.color,
      required this.charging,
      required this.dim});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 58,
      height: 104,
      child: CustomPaint(
        painter: _BatteryPainter(
          percent: percent.clamp(0, 100),
          color: dim ? AppColors.graphite : color,
          charging: charging,
        ),
      ),
    );
  }
}

class _BatteryPainter extends CustomPainter {
  final int percent;
  final Color color;
  final bool charging;
  _BatteryPainter(
      {required this.percent, required this.color, required this.charging});

  @override
  void paint(Canvas canvas, Size size) {
    final capH = size.height * 0.07;
    final bodyTop = capH;
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, bodyTop, size.width, size.height - bodyTop),
      const Radius.circular(10),
    );
    // Cap.
    final capRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.3, 0, size.width * 0.4, capH + 2),
      const Radius.circular(3),
    );
    final outline = Paint()
      ..color = AppColors.hairline
      ..style = PaintingStyle.fill;
    canvas.drawRRect(capRect, Paint()..color = AppColors.hairline);
    canvas.drawRRect(bodyRect, outline);

    // Fill from the bottom up.
    final inset = 5.0;
    final innerTop = bodyTop + inset;
    final innerBottom = size.height - inset;
    final innerH = innerBottom - innerTop;
    final fillH = innerH * (percent / 100.0);
    final fillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(inset, innerBottom - fillH, size.width - inset * 2, fillH),
      const Radius.circular(6),
    );
    canvas.drawRRect(fillRect, Paint()..color = color);

    if (charging) {
      // A simple lightning bolt centred on the body.
      final cx = size.width / 2;
      final cy = bodyTop + (size.height - bodyTop) / 2;
      final bolt = Path()
        ..moveTo(cx + 6, cy - 20)
        ..lineTo(cx - 8, cy + 4)
        ..lineTo(cx, cy + 4)
        ..lineTo(cx - 6, cy + 22)
        ..lineTo(cx + 10, cy - 6)
        ..lineTo(cx + 1, cy - 6)
        ..close();
      canvas.drawPath(bolt, Paint()..color = Colors.white.withValues(alpha: 0.95));
      canvas.drawPath(
          bolt,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = color.withValues(alpha: 0.5));
    }
  }

  @override
  bool shouldRepaint(_BatteryPainter old) =>
      old.percent != percent || old.color != color || old.charging != charging;
}

class _StateLine extends StatelessWidget {
  final Snapshot snap;
  final Color color;
  const _StateLine({required this.snap, required this.color});

  @override
  Widget build(BuildContext context) {
    final String text;
    final IconData icon;
    if (!snap.hasReading) {
      text = 'Waiting for first reading';
      icon = Icons.hourglass_empty;
    } else if (!snap.reachable) {
      text = 'MiFi not reachable';
      icon = Icons.wifi_off_rounded;
    } else if (snap.charging) {
      text = 'Charging';
      icon = Icons.bolt_rounded;
    } else {
      text = 'On battery';
      icon = Icons.battery_5_bar_rounded;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Text(text,
              style: TextStyle(
                  color: color, fontSize: 17, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ReachabilityPill extends StatelessWidget {
  final bool reachable;
  const _ReachabilityPill({required this.reachable});
  @override
  Widget build(BuildContext context) {
    final c = reachable ? AppColors.teal : AppColors.graphite;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(reachable ? 'Live' : 'Offline',
          style: TextStyle(color: c, fontSize: 13, fontWeight: FontWeight.w600)),
    ]);
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _MetaRow(
      {required this.label, required this.value, this.valueColor});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(color: AppColors.graphite, fontSize: 15)),
          const Spacer(),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.right,
                style: TextStyle(
                    color: valueColor ?? AppColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _NotifBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _NotifBanner({required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.amber.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          const Icon(Icons.notifications_off_rounded,
              color: AppColors.amber, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Notifications are off, so low and full alerts won\'t show. '
              'Tap to turn them on.',
              style: TextStyle(color: AppColors.ink, fontSize: 13.5),
            ),
          ),
        ]),
      ),
    );
  }
}
