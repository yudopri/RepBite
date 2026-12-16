import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/core/utils/volume_calculator.dart';

enum _Metric { volume, oneRepMax }

typedef _Point = ({DateTime date, double volumeKg, double oneRepMaxKg});

/// Progress charts: total volume (Σ kg×rep) and estimated 1RM (Epley)
/// per exercise over completed sessions. Data comes entirely from the
/// local DB — fully usable offline.
final class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

final class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  Map<String, ({String label, List<_Point> points})> _history = {};
  String? _selectedKey;
  _Metric _metric = _Metric.volume;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final dao = ref.read(workoutDaoProvider);
      final sessions = await dao.completedSessionsNewestFirst();
      final chronological = sessions.reversed.toList();

      final history = <String, ({String label, List<_Point> points})>{};
      for (final session in chronological) {
        final sets = await dao.getSetsForSession(session.id);
        final byExercise = <String, List<({double weightKg, int reps})>>{};
        final labels = <String, String>{};
        for (final set in sets) {
          if (!set.isCompleted || set.isWarmup) continue;
          final key = set.exerciseId ?? set.exerciseNameSnapshot;
          labels[key] = set.exerciseNameSnapshot;
          byExercise
              .putIfAbsent(key, () => [])
              .add((weightKg: set.weightKg, reps: set.reps));
        }
        for (final entry in byExercise.entries) {
          final target = history.putIfAbsent(
            entry.key,
            () => (label: labels[entry.key]!, points: <_Point>[]),
          );
          target.points.add((
            date: session.startedAt,
            volumeKg: totalVolumeKg(entry.value),
            oneRepMaxKg: bestEstimatedOneRepMaxKg(entry.value),
          ));
        }
      }

      if (!mounted) return;
      setState(() {
        _history = history;
        _selectedKey = history.keys.isEmpty ? null : history.keys.first;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  String _fmtDate(DateTime d) => '${d.day}/${d.month}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Grafik progres')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Gagal memuat progres:\n$_error', textAlign: TextAlign.center)))
          : _history.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Belum ada sesi selesai. Selesaikan latihan pertamamu untuk melihat grafik volume & estimasi 1RM.', textAlign: TextAlign.center),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    value: _selectedKey,
                    decoration: const InputDecoration(labelText: 'Gerakan'),
                    items: _history.entries
                        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value.label)))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedKey = v),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<_Metric>(
                    segments: const [
                      ButtonSegment(value: _Metric.volume, label: Text('Total volume (kg)')),
                      ButtonSegment(value: _Metric.oneRepMax, label: Text('Estimasi 1RM (kg)')),
                    ],
                    selected: {_metric},
                    onSelectionChanged: (s) => setState(() => _metric = s.first),
                  ),
                  const SizedBox(height: 16),
                  Expanded(child: _chart(theme)),
                  const SizedBox(height: 8),
                  Text(
                    'Volume = Σ beban × repetisi per sesi. 1RM memakai rumus Epley: kg × (1 + rep/30).',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _chart(ThemeData theme) {
    final entry = _history[_selectedKey];
    if (entry == null || entry.points.isEmpty) {
      return const Center(child: Text('Tidak ada data untuk gerakan ini.'));
    }
    final points = entry.points;
    final values = points.map((p) => _metric == _Metric.volume ? p.volumeKg : p.oneRepMaxKg).toList();
    final spots = [
      for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), values[i]),
    ];
    final maxY = values.reduce((a, b) => a > b ? a : b) * 1.15;

    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: points.length > 8 ? (points.length / 5).ceilToDouble() : 1,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= points.length) return const SizedBox.shrink();
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  child: Text(_fmtDate(points[i].date), style: const TextStyle(fontSize: 10)),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (value, meta) =>
                  Text(value.toInt().toString(), style: const TextStyle(fontSize: 10)),
            ),
          ),
        ),
        borderData: FlBorderData(show: true),
        minY: 0,
        maxY: maxY == 0 ? 1 : maxY,
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: theme.colorScheme.primary,
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: theme.colorScheme.primary.withOpacity(0.18),
            ),
          ),
        ],
      ),
    );
  }
}
