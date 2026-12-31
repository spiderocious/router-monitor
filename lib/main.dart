import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import 'src/notifications.dart';
import 'src/reading_log.dart';
import 'src/ui/dashboard_screen.dart';
import 'src/ui/logs_screen.dart';
import 'src/ui/now_screen.dart';
import 'src/ui/theme.dart';

/// Channel to native for scheduling the background worker.
const MethodChannel _bg = MethodChannel('mifi_battery/bg');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HomeWidget.setAppGroupId('group.com.feranmi.mifi_battery');
  await Notifications.init();
  // Trim old history on launch (keeps the DB bounded).
  ReadingLog.instance.prune();
  // Schedule the 15-min native background refresh from the app itself, so
  // alerts + logging run even with no widget on the home screen.
  try {
    await _bg.invokeMethod('scheduleRefresh');
  } on PlatformException catch (_) {
    // Non-fatal.
  }
  runApp(const MifiApp());
}

class MifiApp extends StatelessWidget {
  const MifiApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MiFi Battery',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const RootShell(),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;
  final _pages = const [NowScreen(), DashboardScreen(), LogsScreen()];
  static const _titles = ['Now', 'History', 'Logs'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index],
            style:
                const TextStyle(fontWeight: FontWeight.w700, fontSize: 20)),
      ),
      body: SafeArea(
        child: IndexedStack(index: _index, children: _pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.teal.withValues(alpha: 0.14),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.bolt_outlined),
            selectedIcon: Icon(Icons.bolt_rounded, color: AppColors.teal),
            label: 'Now',
          ),
          NavigationDestination(
            icon: Icon(Icons.show_chart_outlined),
            selectedIcon:
                Icon(Icons.show_chart_rounded, color: AppColors.teal),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.table_rows_outlined),
            selectedIcon:
                Icon(Icons.table_rows_rounded, color: AppColors.teal),
            label: 'Logs',
          ),
        ],
      ),
    );
  }
}
