import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart' hide Threshold;
import 'package:go_router/go_router.dart';
import '../../../config/theme.dart';
import '../../../domain/equipment.dart';
import '../../../domain/forecast.dart';
import '../../../domain/maintenance.dart';
import '../../../domain/pond.dart';
import '../../../domain/threshold.dart';
import '../../../infrastructure/api_error.dart';
import '../../../infrastructure/equipment_service.dart';
import '../../../infrastructure/forecast_service.dart';
import '../../../infrastructure/maintenance_service.dart';
import '../../../infrastructure/pond_service.dart';
import '../../../infrastructure/threshold_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/operator_layout.dart';
import 'operator_pond_care_section.dart';
import 'operator_state_views.dart';

class OperatorPondDetailPage extends StatefulWidget {
  final int pondId;
  const OperatorPondDetailPage({super.key, required this.pondId});

  @override
  State<OperatorPondDetailPage> createState() => _OperatorPondDetailPageState();
}

class _OperatorPondDetailPageState extends State<OperatorPondDetailPage> {
  Pond? _pond;
  List<SensorReading> _status = [];
  List<HistoricalReading> _historical = [];
  List<Equipment> _equipment = [];
  Threshold? _threshold;
  PhForecast _forecast = PhForecast.noData;
  List<MaintenanceRecord> _maintenance = [];
  bool _loading = true;
  bool _offline = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _offline = false;
      _error = null;
    });
    try {
      final pond = await getPond(widget.pondId);
      final results = await Future.wait([
        getTelemetryStatus(widget.pondId),
        getTelemetryHistorical(widget.pondId, timeFilter: 'DAILY'),
        getThresholds(pond.species),
      ]);
      PhForecast forecast = PhForecast.noData;
      try {
        forecast = await getPhForecast(widget.pondId);
      } catch (_) {}

      List<MaintenanceRecord> maintenance = [];
      try {
        maintenance = await getMaintenance(widget.pondId);
      } catch (_) {}

      List<Equipment> pondEquipment = [];
      try {
        final allEquipment = await getEquipment();
        pondEquipment =
            allEquipment.where((e) => e.pondId == widget.pondId).toList();
      } catch (_) {}

      if (mounted) {
        setState(() {
          _pond = pond;
          _status = results[0] as List<SensorReading>;
          _historical = results[1] as List<HistoricalReading>;
          _threshold = results[2] as Threshold?;
          _forecast = forecast;
          _maintenance = maintenance;
          _equipment = pondEquipment;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      final offline = isOfflineError(e);
      setState(() {
        _loading = false;
        _offline = offline;
        _error = offline
            ? context.tr('operator.offlineTitle')
            : apiErrorMessage(
                e,
                fallback: context.tr('operator.loadErrorPondDetail'),
              );
      });
    }
  }

  Future<void> _reloadCareData() async {
    try {
      final results = await Future.wait([
        getPhForecast(widget.pondId),
        getMaintenance(widget.pondId),
      ]);
      if (mounted) {
        setState(() {
          _forecast = results[0] as PhForecast;
          _maintenance = results[1] as List<MaintenanceRecord>;
        });
      }
    } catch (_) {}
  }

  SensorReading? _get(String key) => findSensorReading(_status, key);

  List<double> _series(String key) {
    var vals = _historical
        .where((h) => matchesSensorType(h.sensorType, key))
        .map((h) => h.avgValue)
        .toList();

    if (vals.isEmpty) {
      vals = _status
          .where((r) => matchesSensorType(r.sensorType, key))
          .map((r) => r.value)
          .toList()
          .reversed
          .toList();
    }

    return vals;
  }

  String _lastReadingLabel(BuildContext context) {
    if (_status.isEmpty) return context.tr('common.noData');
    final parsed = _status
        .map((r) => (raw: r.timestamp, dt: DateTime.tryParse(r.timestamp)?.toLocal()))
        .where((e) => e.dt != null)
        .toList();
    if (parsed.isEmpty) return context.tr('common.noData');
    parsed.sort((a, b) => b.dt!.compareTo(a.dt!));
    final rel = formatRelativeTimestamp(context, parsed.first.raw);
    return rel.isEmpty
        ? context.tr('common.noData')
        : context.tr('operator.lastReading', {'time': rel});
  }

  @override
  Widget build(BuildContext context) {
    final pond = _pond;
    final hasReadings = _status.isNotEmpty;

    return OperatorLayout(
      currentRoute: '/op/home',
      child: SafeArea(
        child: Column(
          children: [
            Container(
              color: kSurface,
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 10),
              child: Row(
                children: [
                  IconButton(
                    tooltip: context.tr('operator.back'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.arrow_back_ios, color: kNavy, size: 20),
                    onPressed: () => context.go('/op/home'),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pond?.name ??
                              context.tr(
                                'operator.pondFallback',
                                {'id': widget.pondId},
                              ),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: kNavy,
                          ),
                        ),
                        if (pond != null)
                          Text(
                            '${pond.species} · ${pond.volume.toStringAsFixed(0)} L',
                            style: const TextStyle(
                              fontSize: 12,
                              color: kTextSecondary,
                            ),
                          ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: hasReadings ? kSuccess : kTextSecondary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Text(
                              hasReadings
                                  ? '${context.tr('operator.live')} · ${_lastReadingLabel(context)}'
                                  : context.tr('common.noData'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: hasReadings ? kSuccess : kTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) return const OperatorLoadingView();
    if (_offline) return OperatorStateView.offline(context, onRetry: _load);
    if (_error != null) {
      return OperatorStateView.error(
        context,
        message: _error!,
        onRetry: _load,
      );
    }

    final minTemp = _threshold?.minTemperature ?? 20.0;
    final maxTemp = _threshold?.maxTemperature ?? 30.0;
    final minTurb = _threshold?.minTurbidity ?? 0.0;
    final maxTurb = _threshold?.maxTurbidity ?? 5.0;
    final minPh = _threshold?.minPh ?? 6.5;
    final maxPh = _threshold?.maxPh ?? 8.0;
    final minIca = _threshold?.ica ?? 40.0;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _MetricCard(
            label: context.tr('common.temperature').toUpperCase(),
            reading: _get('TEMP'),
            unit: '°C',
            decimals: 2,
            bars: _series('TEMP'),
            okMin: minTemp,
            okMax: maxTemp,
            rangeText: context.tr('operator.rangeLabel', {
              'min': minTemp.toStringAsFixed(1),
              'max': '${maxTemp.toStringAsFixed(1)} °C',
            }),
            featured: true,
          ),
          const SizedBox(height: 12),
          _MetricCard(
            label: context.tr('common.ph').toUpperCase(),
            reading: _get('PH'),
            unit: '',
            decimals: 2,
            bars: _series('PH'),
            okMin: minPh,
            okMax: maxPh,
            rangeText: context.tr('operator.rangeLabel', {
              'min': minPh.toStringAsFixed(1),
              'max': maxPh.toStringAsFixed(1),
            }),
          ),
          const SizedBox(height: 12),
          _MetricCard(
            label: context.tr('common.turbidity').toUpperCase(),
            reading: _get('TURB'),
            unit: 'NTU',
            decimals: 2,
            bars: _series('TURB'),
            okMin: minTurb,
            okMax: maxTurb,
            rangeText: context.tr('operator.rangeLabel', {
              'min': minTurb.toStringAsFixed(1),
              'max': '${maxTurb.toStringAsFixed(1)} NTU',
            }),
          ),
          const SizedBox(height: 12),
          _MetricCard(
            label:
                '${context.tr('operator.shortIca')} (${context.tr('common.ica').toUpperCase()})',
            reading: _get('ICA'),
            unit: 'pts',
            decimals: 1,
            bars: _series('ICA'),
            okMin: minIca,
            okMax: 100.0,
            rangeText: context.tr('operator.minLabel', {
              'min': '${minIca.toStringAsFixed(0)} pts',
            }),
          ),
          const SizedBox(height: 16),
          OperatorPondCareSection(
            pondId: widget.pondId,
            forecast: _forecast,
            maintenanceHistory: _maintenance,
            onMaintenanceRecorded: _reloadCareData,
          ),
          const SizedBox(height: 24),
          Text(
            context.tr('operator.pondSensors'),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: kNavy,
            ),
          ),
          const SizedBox(height: 12),
          if (_equipment.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kBorder),
              ),
              child: Text(
                context.tr('operator.noLinkedEquipment'),
                style: const TextStyle(color: kTextSecondary),
              ),
            )
          else
            ..._equipment.map((e) => _EquipRow(eq: e)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.bar_chart, size: 18),
              label: Text(context.tr('operator.viewFullHistory')),
              style: ElevatedButton.styleFrom(
                backgroundColor: kNavy,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => context.go('/op/history/${widget.pondId}'),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final SensorReading? reading;
  final String unit;
  final int decimals;
  final List<double> bars;
  final double okMin;
  final double okMax;
  final String rangeText;
  final bool featured;

  const _MetricCard({
    required this.label,
    required this.reading,
    required this.unit,
    required this.decimals,
    required this.bars,
    required this.okMin,
    required this.okMax,
    required this.rangeText,
    this.featured = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = featured ? kNavy : kSurface;
    final textPrimary = featured ? Colors.white : kNavy;
    final textSub = featured ? const Color(0xFF94A3B8) : kTextSecondary;

    final hasValue = reading != null;
    final val = reading?.value ?? 0;
    final isOk = hasValue && val >= okMin && val <= okMax;

    final Color statusColor;
    final String statusText;
    if (!hasValue) {
      statusColor = textSub;
      statusText = context.tr('operator.statusNoData');
    } else if (isOk) {
      statusColor = kSuccess;
      statusText = context.tr('operator.statusStable');
    } else {
      statusColor = kError;
      statusText = context.tr('operator.statusAlert');
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: featured ? null : Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: textSub,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              if (bars.isNotEmpty) ...[
                Text(
                  context.tr('operator.readingsCount', {'count': bars.length}),
                  style: TextStyle(
                    fontSize: 10,
                    color: textSub,
                    fontStyle: FontStyle.italic,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                hasValue ? val.toStringAsFixed(decimals) : '--',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: TextStyle(
                    fontSize: 16,
                    color: textSub,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            rangeText,
            style: TextStyle(fontSize: 12, color: textSub),
          ),
          const SizedBox(height: 12),
          if (bars.isEmpty)
            Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: featured
                    ? Colors.white.withValues(alpha: 0.06)
                    : kBackground,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                context.tr('operator.noHistoryYet'),
                style: TextStyle(fontSize: 12, color: textSub),
              ),
            )
          else
            _MiniLineChart(
              values: bars.length > 10 ? bars.sublist(bars.length - 10) : bars,
              featured: featured,
              okMax: okMax,
            ),
        ],
      ),
    );
  }
}

class _MiniLineChart extends StatelessWidget {
  final List<double> values;
  final bool featured;
  final double okMax;

  const _MiniLineChart({
    required this.values,
    this.featured = false,
    required this.okMax,
  });

  @override
  Widget build(BuildContext context) {
    final lineColor = featured ? const Color(0xFF22D3EE) : kPrimary;
    final gradientTop = featured
        ? const Color(0xFF22D3EE).withValues(alpha: 0.4)
        : kPrimary.withValues(alpha: 0.3);
    final gradientBottom = featured
        ? const Color(0xFF22D3EE).withValues(alpha: 0.0)
        : kPrimary.withValues(alpha: 0.0);

    final spots = values
        .asMap()
        .entries
        .map((e) => FlSpot(e.key.toDouble(), e.value))
        .toList();

    final minY = values.reduce((a, b) => a < b ? a : b);
    final maxYData = values.reduce((a, b) => a > b ? a : b);
    final maxY = maxYData > okMax ? maxYData : okMax;
    final span = (maxY - minY).abs();
    final padding = span < 0.5 ? 1.0 : span * 0.2;

    return SizedBox(
      height: 52,
      child: LineChart(
        LineChartData(
          gridData: const FlGridData(show: false),
          titlesData: const FlTitlesData(show: false),
          borderData: FlBorderData(show: false),
          minY: minY - padding,
          maxY: maxY + padding,
          lineTouchData: const LineTouchData(enabled: false),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              HorizontalLine(
                y: okMax,
                color: kError.withValues(alpha: 0.8),
                strokeWidth: 1.5,
                dashArray: [4, 4],
              ),
            ],
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: spots.length > 2,
              curveSmoothness: 0.35,
              color: lineColor,
              barWidth: 2,
              dotData: FlDotData(show: spots.length == 1),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [gradientTop, gradientBottom],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EquipRow extends StatelessWidget {
  final Equipment eq;
  const _EquipRow({required this.eq});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: kNavy,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              eq.isSensor ? Icons.sensors : Icons.settings_remote_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eq.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kNavy,
                  ),
                ),
                Text(
                  '${eq.type} · ${eq.physicalCode}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: kPrimary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              eq.isLinked
                  ? context.tr('operator.linked')
                  : eq.status,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: kPrimaryDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
