import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../forecast.dart';
import '../reading_log.dart';
import 'format.dart';
import 'theme.dart';

/// Time ranges the history view can show.
enum HistoryRange {
  h6('6h', Duration(hours: 6)),
  h24('24h', Duration(hours: 24)),
  d7('7d', Duration(days: 7));

  const HistoryRange(this.label, this.span);
  final String label;
  final Duration span;
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with AutomaticKeepAliveClientMixin {
  HistoryRange _range = HistoryRange.h24;
  List<Reading> _readings = const [];
  Forecast _forecast = Forecast.none;
  int _total = 0;
  DateTime? _since;
  bool _loading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final log = ReadingLog.instance;
    final since = DateTime.now().subtract(_range.span);
    final rows = await log.since(since);
    // Forecast always uses full recent history (not just the view window).
    final recent = await log.recent(limit: 400);
    final forecast = Forecaster.fromReadings(recent);
    final total = await log.count();
    final first = await log.firstTimestamp();
    if (!mounted) return;
    setState(() {
      _readings = rows;
      _forecast = forecast;
      _total = total;
      _since = first;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      color: AppColors.teal,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _ForecastHeadline(forecast: _forecast, readings: _readings),
          const SizedBox(height: 20),
          _RangeTabs(
            value: _range,
            onChanged: (r) {
              setState(() => _range = r);
              _load();
            },
          ),
          const SizedBox(height: 12),
          _ChartCard(
            readings: _readings,
            range: _range,
            forecast: _forecast,
            loading: _loading,
          ),
          const SizedBox(height: 20),
          _StatsGrid(
            readings: _readings,
            forecast: _forecast,
            total: _total,
            since: _since,
          ),
        ],
      ),
    );
  }
}

class _ForecastHeadline extends StatelessWidget {
  final Forecast forecast;
  final List<Reading> readings;
  const _ForecastHeadline({required this.forecast, required this.readings});

  @override
  Widget build(BuildContext context) {
    final f = forecast;
    final String big;
    final String sub;
    final Color color;

    if (!f.hasEstimate) {
      big = 'Not enough data yet';
      sub = readings.isEmpty
          ? 'Readings will appear as the app polls the MiFi.'
          : 'Collecting readings — an estimate needs a clear trend.';
      color = AppColors.graphite;
    } else if (f.charging) {
      big = '~${fmtDuration(f.timeToTarget!)} to full';
      sub = 'Charging at ${fmtRate(f.ratePerHour)}';
      color = AppColors.teal;
    } else {
      big = '~${fmtDuration(f.timeToTarget!)} left';
      sub = 'Draining at ${fmtRate(f.ratePerHour)}';
      color = f.ratePerHour < -8 ? AppColors.amber : AppColors.ink;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(f.charging ? 'Time to full' : 'Estimated runtime',
              style: TextStyle(
                  color: AppColors.graphite,
                  fontSize: 13,
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          Text(big,
              style: TextStyle(
                  color: color,
                  fontSize: 30,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  fontFeatures: tabularFigures)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(sub,
                    style:
                        TextStyle(color: AppColors.graphite, fontSize: 14)),
              ),
              if (f.hasEstimate) _ConfidenceChip(confidence: f.confidence),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConfidenceChip extends StatelessWidget {
  final double confidence;
  const _ConfidenceChip({required this.confidence});
  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (confidence) {
      >= 0.66 => ('High confidence', AppColors.green),
      >= 0.33 => ('Rough estimate', AppColors.amber),
      _ => ('Very rough', AppColors.graphite),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
    );
  }
}

class _RangeTabs extends StatelessWidget {
  final HistoryRange value;
  final ValueChanged<HistoryRange> onChanged;
  const _RangeTabs({required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        children: HistoryRange.values.map((r) {
          final sel = r == value;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(r),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: sel ? AppColors.teal : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Center(
                  child: Text(r.label,
                      style: TextStyle(
                          color: sel ? Colors.white : AppColors.graphite,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final List<Reading> readings;
  final HistoryRange range;
  final Forecast forecast;
  final bool loading;
  const _ChartCard({
    required this.readings,
    required this.range,
    required this.forecast,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 240,
      padding: const EdgeInsets.fromLTRB(8, 18, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.hairline),
      ),
      child: loading
          ? const Center(
              child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppColors.teal)))
          : readings.length < 2
              ? Center(
                  child: Text('No readings in this range yet',
                      style: TextStyle(color: AppColors.graphite)))
              : _buildChart(context),
    );
  }

  Widget _buildChart(BuildContext context) {
    final reachable = readings.where((r) => r.reachable).toList();
    if (reachable.length < 2) {
      return Center(
          child: Text('No readings in this range yet',
              style: TextStyle(color: AppColors.graphite)));
    }

    final minX = reachable.first.ts.toDouble();
    double maxX = reachable.last.ts.toDouble();

    final spots = reachable
        .map((r) => FlSpot(r.ts.toDouble(), r.percent.toDouble()))
        .toList();

    // Projection line (dotted) to the target, if we have a forecast.
    List<FlSpot>? projSpots;
    final last = reachable.last;
    final proj = forecast.projectionEndpoint(last.ts, last.percent);
    if (proj != null) {
      projSpots = [
        FlSpot(last.ts.toDouble(), last.percent.toDouble()),
        FlSpot(proj.ts.toDouble(), proj.percent),
      ];
      if (proj.ts.toDouble() > maxX) maxX = proj.ts.toDouble();
    }

    final span = maxX - minX;
    final lineColor = AppColors.level(last.percent, last.charging,
        reachable: true);

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: 0,
        maxY: 100,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: 25,
          getDrawingHorizontalLine: (v) =>
              const FlLine(color: AppColors.hairline, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 25,
              reservedSize: 34,
              getTitlesWidget: (v, meta) => Text('${v.toInt()}',
                  style: TextStyle(
                      color: AppColors.graphite,
                      fontSize: 11,
                      fontFeatures: tabularFigures)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: span / 2.0001,
              getTitlesWidget: (v, meta) {
                final t = DateTime.fromMillisecondsSinceEpoch(v.toInt());
                final label = range == HistoryRange.d7
                    ? fmtDayTime(t).split(',').first
                    : fmtClock(t).substring(0, 5);
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(label,
                      style: TextStyle(
                          color: AppColors.graphite, fontSize: 10.5)),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.ink,
            getTooltipItems: (items) => items.map((it) {
              final t = DateTime.fromMillisecondsSinceEpoch(it.x.toInt());
              return LineTooltipItem(
                '${it.y.toInt()}%\n${fmtClock(t)}',
                const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              );
            }).toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: false,
            color: lineColor,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: lineColor.withValues(alpha: 0.10),
            ),
          ),
          if (projSpots != null)
            LineChartBarData(
              spots: projSpots,
              isCurved: false,
              color: lineColor.withValues(alpha: 0.55),
              barWidth: 2,
              dashArray: [5, 5],
              dotData: const FlDotData(show: false),
            ),
        ],
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  final List<Reading> readings;
  final Forecast forecast;
  final int total;
  final DateTime? since;
  const _StatsGrid({
    required this.readings,
    required this.forecast,
    required this.total,
    required this.since,
  });

  @override
  Widget build(BuildContext context) {
    final reachable = readings.where((r) => r.reachable).toList();
    final percents = reachable.map((r) => r.percent).toList();
    final hi = percents.isEmpty ? null : percents.reduce((a, b) => a > b ? a : b);
    final lo = percents.isEmpty ? null : percents.reduce((a, b) => a < b ? a : b);
    final gaps = readings.where((r) => !r.reachable).length;

    final tiles = <Widget>[
      _StatTile(
        label: 'Current rate',
        value: forecast.hasEstimate ? fmtRate(forecast.ratePerHour) : '—',
      ),
      _StatTile(
        label: 'Range (this view)',
        value: hi == null ? '—' : '$lo–$hi%',
      ),
      _StatTile(
        label: 'Readings logged',
        value: '$total',
      ),
      _StatTile(
        label: 'Logging since',
        value: since == null ? '—' : fmtDayTime(since!).split(',').first,
      ),
      _StatTile(
        label: 'Samples in view',
        value: '${readings.length}',
      ),
      _StatTile(
        label: 'Unreachable in view',
        value: '$gaps',
        valueColor: gaps > 0 ? AppColors.amber : null,
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.4,
      children: tiles,
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _StatTile({required this.label, required this.value, this.valueColor});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.graphite, fontSize: 12.5)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  color: valueColor ?? AppColors.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  fontFeatures: tabularFigures)),
        ],
      ),
    );
  }
}
