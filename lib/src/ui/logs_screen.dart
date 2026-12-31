import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../log_view.dart';
import '../reading_log.dart';
import 'format.dart';
import 'theme.dart';

/// Browsable table of the stored readings, with a text filter, a
/// "unique %" collapse toggle, a per-row detail sheet, and CSV export to
/// the clipboard (exports exactly what's shown).
class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});
  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen>
    with AutomaticKeepAliveClientMixin {
  List<Reading> _all = const [];
  bool _unique = false;
  String _query = '';
  bool _loading = true;
  final _searchCtrl = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rows = await ReadingLog.instance.all(limit: 5000);
    if (!mounted) return;
    setState(() {
      _all = rows;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Reading> get _shown =>
      LogView.apply(rows: _all, uniquePercent: _unique, query: _query);

  Future<void> _export() async {
    final rows = _shown;
    final csv = LogView.toCsv(rows);
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    final filtered = _unique || _query.trim().isNotEmpty;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.ink,
        content: Text(
          'Copied ${rows.length} ${filtered ? 'filtered ' : ''}rows as CSV',
          style: const TextStyle(color: Colors.white),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final shown = _shown;
    return Column(
      children: [
        _Controls(
          controller: _searchCtrl,
          unique: _unique,
          onQuery: (q) => setState(() => _query = q),
          onUnique: (v) => setState(() => _unique = v),
          onExport: shown.isEmpty ? null : _export,
          shownCount: shown.length,
          totalCount: _all.length,
        ),
        const Divider(height: 1, color: AppColors.hairline),
        Expanded(
          child: _loading
              ? const Center(
                  child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.teal)))
              : shown.isEmpty
                  ? _Empty(hasRows: _all.isNotEmpty)
                  : RefreshIndicator(
                      color: AppColors.teal,
                      onRefresh: _load,
                      child: _Table(
                        rows: shown,
                        allRows: _all,
                        onView: _showDetail,
                      ),
                    ),
        ),
      ],
    );
  }

  void _showDetail(Reading r) {
    // Find the chronologically-previous stored reading for a delta.
    Reading? prev;
    for (final x in _all) {
      if (x.ts < r.ts) {
        if (prev == null || x.ts > prev.ts) prev = x;
      }
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _DetailSheet(reading: r, previous: prev),
    );
  }
}

class _Controls extends StatelessWidget {
  final TextEditingController controller;
  final bool unique;
  final ValueChanged<String> onQuery;
  final ValueChanged<bool> onUnique;
  final VoidCallback? onExport;
  final int shownCount;
  final int totalCount;
  const _Controls({
    required this.controller,
    required this.unique,
    required this.onQuery,
    required this.onUnique,
    required this.onExport,
    required this.shownCount,
    required this.totalCount,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onQuery,
                  style: const TextStyle(fontSize: 15),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Filter by date or %',
                    hintStyle: TextStyle(color: AppColors.graphite),
                    prefixIcon: const Icon(Icons.search_rounded,
                        size: 20, color: AppColors.graphite),
                    suffixIcon: controller.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            color: AppColors.graphite,
                            onPressed: () {
                              controller.clear();
                              onQuery('');
                            },
                          ),
                    filled: true,
                    fillColor: AppColors.surface,
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 10),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.hairline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: AppColors.teal, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _ExportButton(onTap: onExport),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _UniqueToggle(value: unique, onChanged: onUnique),
              const Spacer(),
              Text(
                shownCount == totalCount
                    ? '$totalCount readings'
                    : '$shownCount of $totalCount',
                style: TextStyle(color: AppColors.graphite, fontSize: 12.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UniqueToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _UniqueToggle({required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 22,
            height: 22,
            child: Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              activeColor: AppColors.teal,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 8),
          const Text('Unique % only',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
        ]),
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  final VoidCallback? onTap;
  const _ExportButton({required this.onTap});
  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: enabled ? AppColors.teal : AppColors.hairline,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.copy_rounded,
                size: 17, color: enabled ? Colors.white : AppColors.graphite),
            const SizedBox(width: 6),
            Text('Export',
                style: TextStyle(
                    color: enabled ? Colors.white : AppColors.graphite,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

class _Table extends StatelessWidget {
  final List<Reading> rows;
  final List<Reading> allRows;
  final ValueChanged<Reading> onView;
  const _Table(
      {required this.rows, required this.allRows, required this.onView});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header row.
        Container(
          color: AppColors.paper,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: const [
              Expanded(flex: 5, child: _Head('Date')),
              Expanded(flex: 2, child: _Head('%')),
              Expanded(flex: 3, child: _Head('Status')),
              SizedBox(width: 56),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.hairline),
        Expanded(
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: rows.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.hairline),
            itemBuilder: (_, i) => _Row(reading: rows[i], onView: onView),
          ),
        ),
      ],
    );
  }
}

class _Head extends StatelessWidget {
  final String text;
  const _Head(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          color: AppColors.graphite,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2));
}

class _Row extends StatelessWidget {
  final Reading reading;
  final ValueChanged<Reading> onView;
  const _Row({required this.reading, required this.onView});

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final color = AppColors.level(r.percent, r.charging, reachable: r.reachable);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(fmtDayTime(r.time),
                style: const TextStyle(fontSize: 13.5)),
          ),
          Expanded(
            flex: 2,
            child: Text('${r.percent}%',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: r.reachable ? color : AppColors.graphite,
                    fontFeatures: tabularFigures)),
          ),
          Expanded(
            flex: 3,
            child: Row(children: [
              Icon(
                !r.reachable
                    ? Icons.wifi_off_rounded
                    : r.charging
                        ? Icons.bolt_rounded
                        : Icons.battery_std_rounded,
                size: 15,
                color: r.reachable ? color : AppColors.graphite,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  !r.reachable
                      ? 'Offline'
                      : r.charging
                          ? 'Charging'
                          : 'Battery',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5, color: AppColors.graphite),
                ),
              ),
            ]),
          ),
          SizedBox(
            width: 56,
            child: TextButton(
              onPressed: () => onView(r),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.teal,
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('View',
                  style:
                      TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailSheet extends StatelessWidget {
  final Reading reading;
  final Reading? previous;
  const _DetailSheet({required this.reading, required this.previous});

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final color = AppColors.level(r.percent, r.charging, reachable: r.reachable);

    String deltaText = '—';
    if (previous != null) {
      final dPct = r.percent - previous!.percent;
      final dMs = r.ts - previous!.ts;
      final dur = Duration(milliseconds: dMs);
      final sign = dPct > 0 ? '+' : '';
      deltaText = '$sign$dPct% over ${fmtDuration(dur)}';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('${r.percent}%',
                style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                    color: r.reachable ? color : AppColors.graphite,
                    fontFeatures: tabularFigures)),
            const SizedBox(width: 12),
            Icon(
              r.charging ? Icons.bolt_rounded : Icons.battery_std_rounded,
              color: color,
            ),
          ]),
          const SizedBox(height: 18),
          _DetailRow('Timestamp', fmtFull(r.time)),
          _DetailRow('Percentage', '${r.percent}%'),
          _DetailRow('Charging', r.charging ? 'Yes' : 'No'),
          _DetailRow('MiFi reachable', r.reachable ? 'Yes' : 'No'),
          _DetailRow('Change from previous', deltaText),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow(this.label, this.value);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label,
                style: TextStyle(color: AppColors.graphite, fontSize: 14)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 14.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final bool hasRows;
  const _Empty({required this.hasRows});
  @override
  Widget build(BuildContext context) {
    return ListView(
      // scrollable so pull-to-refresh works even when empty
      children: [
        const SizedBox(height: 120),
        Icon(Icons.inbox_rounded, size: 44, color: AppColors.hairline),
        const SizedBox(height: 12),
        Center(
          child: Text(
            hasRows ? 'No rows match your filter' : 'No readings logged yet',
            style: TextStyle(color: AppColors.graphite, fontSize: 15),
          ),
        ),
      ],
    );
  }
}
