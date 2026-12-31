import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import 'src/constants.dart';
import 'src/notifications.dart';
import 'src/refresh_service.dart';
import 'src/store.dart';

/// Channel to native for scheduling the background worker (and, via tap on the
/// widget, launching a refresh).
const MethodChannel _bg = MethodChannel('mifi_battery/bg');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // home_widget needs the app group id on iOS; on Android it's a no-op but
  // harmless, and keeps the API happy.
  await HomeWidget.setAppGroupId('group.com.feranmi.mifi_battery');
  await Notifications.init();
  // Schedule the 15-min native background refresh from the APP (not only when a
  // widget is added), so alerts work with no widget on the home screen.
  try {
    await _bg.invokeMethod('scheduleRefresh');
  } on PlatformException catch (_) {
    // Non-fatal: the live screen still works.
  }
  runApp(const MifiApp());
}

class MifiApp extends StatelessWidget {
  const MifiApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Light mode only (per preference) — no dark theme.
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1E6F5C),
      brightness: Brightness.light,
    );
    return MaterialApp(
      title: 'MiFi Battery',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: scheme, useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  Snapshot _snap = Snapshot.empty;
  String? _error;
  bool _refreshing = false;
  Timer? _poll;
  bool? _notifsEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    // Show whatever we last stored immediately.
    final snap = await Store.load();
    if (mounted) setState(() => _snap = snap);
    // Ask for notifications once (Android 13+); refusal is fine.
    final enabled = await Notifications.areEnabled();
    if (!enabled) {
      await Notifications.requestPermission();
    }
    final nowEnabled = await Notifications.areEnabled();
    if (mounted) setState(() => _notifsEnabled = nowEnabled);
    _startPolling();
    _refresh();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(Config.foregroundPoll, (_) => _refresh());
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Poll only while visible.
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      _refresh();
    } else {
      _stopPolling();
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final outcome = await RefreshService.refreshOnce();
      if (!mounted) return;
      setState(() {
        _snap = outcome.snapshot;
        _error = outcome.error;
      });
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _stopPolling();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reachable = _snap.reachable;
    final hasReading = _snap.hasReading;

    final barColor = !reachable
        ? cs.outline
        : _snap.percent <= Config.lowThreshold && !_snap.charging
            ? Colors.red.shade600
            : _snap.charging
                ? Colors.green.shade600
                : cs.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('MiFi Battery'),
        backgroundColor: cs.primaryContainer,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 12),
            Center(
              child: Text(
                hasReading ? '${_snap.percent}%' : '—',
                style: TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w700,
                  color: barColor,
                ),
              ),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: hasReading ? _snap.percent / 100.0 : 0,
                minHeight: 16,
                backgroundColor: cs.surfaceContainerHighest,
                color: barColor,
              ),
            ),
            const SizedBox(height: 24),
            _InfoRow(
              icon: _snap.charging
                  ? Icons.bolt
                  : Icons.battery_std_outlined,
              label: 'State',
              value: !hasReading
                  ? 'No reading yet'
                  : _snap.charging
                      ? 'Charging'
                      : 'Not charging',
              valueColor: _snap.charging ? Colors.green.shade700 : null,
            ),
            _InfoRow(
              icon: Icons.schedule,
              label: 'Last reading',
              value: _snap.lastOk == null
                  ? '—'
                  : DateFormat('d MMM, HH:mm:ss').format(_snap.lastOk!),
            ),
            _InfoRow(
              icon: reachable ? Icons.wifi : Icons.wifi_off,
              label: 'MiFi',
              value: reachable
                  ? 'Reachable'
                  : 'MiFi not reachable',
              valueColor: reachable ? null : cs.error,
            ),
            if (!reachable && _error != null) ...[
              const SizedBox(height: 4),
              Text('  $_error',
                  style: TextStyle(color: cs.error, fontSize: 12)),
            ],
            const SizedBox(height: 28),
            if (_notifsEnabled == false)
              Card(
                color: cs.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(Icons.notifications_off, color: cs.onErrorContainer),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Notifications are off. Low/full alerts won\'t show. '
                          'Enable them in system settings.',
                          style: TextStyle(color: cs.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Polls every ${Config.foregroundPoll.inSeconds}s while open · '
                'background every ${Config.backgroundPeriod.inMinutes} min',
                style: TextStyle(color: cs.outline, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: cs.primary),
          const SizedBox(width: 14),
          Text(label, style: TextStyle(color: cs.outline, fontSize: 15)),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: valueColor ?? cs.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
