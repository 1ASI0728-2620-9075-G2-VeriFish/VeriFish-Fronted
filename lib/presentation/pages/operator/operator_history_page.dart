import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart' hide Threshold;
import 'package:go_router/go_router.dart';
import '../../../config/theme.dart';
import '../../../domain/pond.dart';
import '../../../domain/threshold.dart';
import '../../../infrastructure/api_error.dart';
import '../../../infrastructure/pond_service.dart';
import '../../../infrastructure/threshold_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/operator_layout.dart';
import 'operator_state_views.dart';

class OperatorHistoryPage extends StatefulWidget {
  final int pondId;
  const OperatorHistoryPage({super.key, required this.pondId});

  @override
  State<OperatorHistoryPage> createState() => _OperatorHistoryPageState();
}

class _OperatorHistoryPageState extends State<OperatorHistoryPage>
    with SingleTickerProviderStateMixin {
  List<SensorReading> _allStatus = [];
  List<HistoricalReading> _allHistorical = [];
  bool _loading = true;
  bool _offline = false;
  String? _error;
  int _filterIndex = 0;
  int _page = 1;
  static const _pageSize = 5;
  DateTime? _customStart;
  DateTime? _customEnd;
  Threshold? _threshold;

  late final AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeIn);
    _load();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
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
        getTelemetryHistorical(widget.pondId, timeFilter: _timeFilter),
        getThresholds(pond.species),
      ]);
      if (mounted) {
        setState(() {
          _allStatus = results[0] as List<SensorReading>;
          _allHistorical = results[1] as List<HistoricalReading>;
          _threshold = results[2] as Threshold?;
          _loading = false;
        });
        _animController.forward(from: 0);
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
                fallback: context.tr('operator.loadErrorHistory'),
              );
      });
    }
  }

  String get _timeFilter => switch (_filterIndex) {
    0 => 'DAILY',
    1 => 'WEEKLY',
    _ => 'MONTHLY',
  };

  Future<void> _loadHistorical() async {
    final historical = await getTelemetryHistorical(
      widget.pondId,
      timeFilter: _timeFilter,
    );
    if (mounted) setState(() => _allHistorical = historical);
  }

  DateTime get _cutoff {
    final now = DateTime.now();
    if (_filterIndex == 0) return DateTime(now.year, now.month, now.day);
    if (_filterIndex == 1) return now.subtract(const Duration(days: 7));
    if (_filterIndex == 2) return now.subtract(const Duration(days: 15));
    return _customStart ?? DateTime(2000);
  }

  List<SensorReading> get _filteredStatus {
    if (_filterIndex == 3 && (_customStart == null || _customEnd == null)) {
      return _allStatus;
    }
    return _allStatus.where((r) {
      final dt = DateTime.tryParse(r.timestamp)?.toLocal();
      if (dt == null) return false;
      if (_filterIndex == 3) {
        final end = _customEnd!.add(const Duration(days: 1));
        return !dt.isBefore(_customStart!) && dt.isBefore(end);
      }
      return !dt.isBefore(_cutoff);
    }).toList();
  }

  List<HistoricalReading> _getHistorical(String key) {
    final list = _allHistorical
        .where((h) => matchesSensorType(h.sensorType, key))
        .toList();
    if (_filterIndex == 3 && (_customStart == null || _customEnd == null)) {
      return list;
    }
    return list.where((h) {
      final dt = DateTime.tryParse(h.periodStart)?.toLocal();
      if (dt == null) return false;
      if (_filterIndex == 3) {
        final end = _customEnd!.add(const Duration(days: 1));
        return !dt.isBefore(_customStart!) && dt.isBefore(end);
      }
      return !dt.isBefore(_cutoff);
    }).toList();
  }

  List<double> _getChartValues(String key) {
    final h = _getHistorical(key);
    List<double> vals;
    if (h.isNotEmpty) {
      vals = h.map((x) => x.avgValue).toList();
    } else {
      vals = _filteredStatus
          .where((r) => matchesSensorType(r.sensorType, key))
          .map((r) => r.value)
          .toList()
          .reversed
          .toList();
    }
    if (vals.length > 15) {
      return vals.sublist(vals.length - 15);
    }
    return vals;
  }

  Future<void> _onFilterTap(int i) async {
    if (i == 3) {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2024),
        lastDate: DateTime.now(),
        initialDateRange: _customStart != null && _customEnd != null
            ? DateTimeRange(start: _customStart!, end: _customEnd!)
            : null,
        builder: (ctx, child) => Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: const ColorScheme.light(
              primary: kPrimary,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        ),
      );
      if (range != null && mounted) {
        setState(() {
          _filterIndex = 3;
          _customStart = range.start;
          _customEnd = range.end;
          _page = 1;
        });
        _animController.forward(from: 0);
        await _loadHistorical();
      }
      return;
    }
    setState(() {
      _filterIndex = i;
      _page = 1;
    });
    _animController.forward(from: 0);
    await _loadHistorical();
  }

  bool _isAlert(SensorReading r) {
    if (matchesSensorType(r.sensorType, 'TEMP')) {
      final min = _threshold?.minTemperature ?? 20.0;
      final max = _threshold?.maxTemperature ?? 30.0;
      return r.value < min || r.value > max;
    }
    if (matchesSensorType(r.sensorType, 'TURB')) {
      final min = _threshold?.minTurbidity ?? 0.0;
      final max = _threshold?.maxTurbidity ?? 5.0;
      return r.value < min || r.value > max;
    }
    if (matchesSensorType(r.sensorType, 'PH')) {
      final min = _threshold?.minPh ?? 6.5;
      final max = _threshold?.maxPh ?? 8.0;
      return r.value < min || r.value > max;
    }
    if (matchesSensorType(r.sensorType, 'ICA')) {
      final min = _threshold?.ica ?? 40.0;
      return r.value < min;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final filters = [
      context.tr('operator.filterToday'),
      context.tr('operator.filter7Days'),
      context.tr('operator.filter15Days'),
      context.tr('operator.filterCustom'),
    ];

    return OperatorLayout(
      currentRoute: '/op/home',
      child: SafeArea(
        child: Column(
          children: [
            Container(
              color: kSurface,
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: context.tr('operator.back'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(
                      Icons.arrow_back_ios,
                      color: kNavy,
                      size: 20,
                    ),
                    onPressed: () => context.go('/op/pond/${widget.pondId}'),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        context.tr('operator.historyTitle'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: kNavy,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildBody(context, filters)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, List<String> filters) {
    if (_loading) return const OperatorLoadingView();
    if (_offline) return OperatorStateView.offline(context, onRetry: _load);
    if (_error != null) {
      return OperatorStateView.error(
        context,
        message: _error!,
        onRetry: _load,
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _FilterTabs(
            filters: filters,
            selected: _filterIndex,
            onSelect: _onFilterTap,
          ),
          if (_filterIndex == 3 && _customStart != null && _customEnd != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${_fmt(_customStart!)} — ${_fmt(_customEnd!)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: kPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(height: 16),
          FadeTransition(
            opacity: _fadeAnim,
            child: Column(
              children: [
                _BarChartCard(
                  title: context.tr('common.temperature').toUpperCase(),
                  values: _getChartValues('TEMP'),
                  okMax: _threshold?.maxTemperature ?? 30.0,
                  okMin: _threshold?.minTemperature ?? 20.0,
                ),
                const SizedBox(height: 16),
                _BarChartCard(
                  title: context.tr('common.ph').toUpperCase(),
                  values: _getChartValues('PH'),
                  okMax: _threshold?.maxPh ?? 8.0,
                  okMin: _threshold?.minPh ?? 6.5,
                ),
                const SizedBox(height: 16),
                _BarChartCard(
                  title: context.tr('common.turbidity').toUpperCase(),
                  values: _getChartValues('TURB'),
                  okMax: _threshold?.maxTurbidity ?? 5.0,
                ),
                const SizedBox(height: 16),
                _BarChartCard(
                  title:
                      '${context.tr('operator.shortIca')} (${context.tr('common.ica').toUpperCase()})',
                  values: _getChartValues('ICA'),
                  okMax: 100.0,
                  okMin: _threshold?.ica ?? 40.0,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FadeTransition(
            opacity: _fadeAnim,
            child: Column(children: _buildReadingGroups(context)),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';

  List<Widget> _buildReadingGroups(BuildContext context) {
    final readings = _filteredStatus;
    if (readings.isEmpty) {
      return [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.tr('operator.noHistoryYet'),
              style: const TextStyle(color: kTextSecondary),
            ),
          ),
        ),
      ];
    }
    final paged = readings.take(_page * _pageSize).toList();
    return [
      ...paged.map((r) => _ReadingCard(reading: r, isAlert: _isAlert(r))),
      if (_page * _pageSize < readings.length)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _LoadMoreButton(onTap: () => setState(() => _page++)),
        ),
    ];
  }
}

class _FilterTabs extends StatelessWidget {
  final List<String> filters;
  final int selected;
  final Future<void> Function(int) onSelect;

  const _FilterTabs({
    required this.filters,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: filters.asMap().entries.map((e) {
        final isSelected = e.key == selected;
        return Expanded(
          child: Semantics(
            button: true,
            selected: isSelected,
            label: e.value,
            child: GestureDetector(
              onTap: () => onSelect(e.key),
              behavior: HitTestBehavior.opaque,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: EdgeInsets.only(
                    right: e.key == filters.length - 1 ? 0 : 8,
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? kNavy : kSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: isSelected ? null : Border.all(color: kBorder),
                  ),
                  child: Text(
                    e.value,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.normal,
                      color: isSelected ? Colors.white : kTextSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _BarChartCard extends StatelessWidget {
  final String title;
  final List<double> values;
  final double okMax;
  final double? okMin;

  const _BarChartCard({
    required this.title,
    required this.values,
    required this.okMax,
    this.okMin,
  });

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kNavy,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF94A3B8),
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(
                context.tr('operator.noHistoryYet'),
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      );
    }

    final maxData = values.reduce((a, b) => a > b ? a : b);
    final maxY = maxData > okMax
        ? maxData + (maxData * 0.15)
        : okMax + (okMax * 0.15);

    final barGroups = values.asMap().entries.map((e) {
      final isAlert = okMin != null
          ? (e.value > okMax || e.value < okMin!)
          : e.value > okMax;
      return BarChartGroupData(
        x: e.key,
        showingTooltipIndicators: [0],
        barRods: [
          BarChartRodData(
            toY: e.value,
            color: isAlert ? kError : const Color(0xFF22D3EE),
            width: 16,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(4),
            ),
          ),
        ],
      );
    }).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kNavy,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF94A3B8),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Text(
                context.tr('operator.readingsCount', {'count': values.length}),
                style: const TextStyle(
                  fontSize: 11,
                  color: kSuccess,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 120,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxY,
                minY: 0,
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                borderData: FlBorderData(show: false),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: okMax,
                      color: kError.withValues(alpha: 0.8),
                      strokeWidth: 1.5,
                      dashArray: [4, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        padding: const EdgeInsets.only(right: 5, bottom: 5),
                        style: const TextStyle(
                          fontSize: 10,
                          color: kError,
                          fontWeight: FontWeight.bold,
                        ),
                        labelResolver: (line) => context.tr(
                          'operator.chartMax',
                          {'v': okMax.toStringAsFixed(1)},
                        ),
                      ),
                    ),
                    if (okMin != null)
                      HorizontalLine(
                        y: okMin!,
                        color: kError.withValues(alpha: 0.8),
                        strokeWidth: 1.5,
                        dashArray: [4, 4],
                        label: HorizontalLineLabel(
                          show: true,
                          alignment: Alignment.bottomRight,
                          padding: const EdgeInsets.only(right: 5, top: 5),
                          style: const TextStyle(
                            fontSize: 10,
                            color: kError,
                            fontWeight: FontWeight.bold,
                          ),
                          labelResolver: (line) => context.tr(
                            'operator.chartMin',
                            {'v': okMin!.toStringAsFixed(1)},
                          ),
                        ),
                      ),
                  ],
                ),
                barTouchData: BarTouchData(
                  enabled: false,
                  touchTooltipData: BarTouchTooltipData(
                    tooltipMargin: 2,
                    getTooltipColor: (_) => Colors.transparent,
                    tooltipPadding: EdgeInsets.zero,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      return BarTooltipItem(
                        rod.toY.toStringAsFixed(1),
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      );
                    },
                  ),
                ),
                barGroups: barGroups,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingCard extends StatelessWidget {
  final SensorReading reading;
  final bool isAlert;
  const _ReadingCard({required this.reading, required this.isAlert});

  String _formattedTime(BuildContext context) {
    try {
      final dt = DateTime.parse(reading.timestamp).toLocal();
      final now = DateTime.now();
      final isToday =
          dt.year == now.year && dt.month == now.month && dt.day == now.day;
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return isToday
          ? '${context.tr('operator.filterToday')}, $h:$m'
          : '${dt.day}/${dt.month}, $h:$m';
    } catch (_) {
      return reading.timestamp;
    }
  }

  String _sensorLabel(BuildContext context) {
    if (matchesSensorType(reading.sensorType, 'TEMP')) {
      return context.tr('common.temperature');
    }
    if (matchesSensorType(reading.sensorType, 'TURB')) {
      return context.tr('common.turbidity');
    }
    if (matchesSensorType(reading.sensorType, 'PH')) {
      return context.tr('common.ph');
    }
    if (matchesSensorType(reading.sensorType, 'ICA')) {
      return context.tr('operator.shortIca');
    }
    return reading.sensorType;
  }

  @override
  Widget build(BuildContext context) {
    final isTemp = matchesSensorType(reading.sensorType, 'TEMP');
    final isTurb = matchesSensorType(reading.sensorType, 'TURB');
    final isPh = matchesSensorType(reading.sensorType, 'PH');
    final isIca = matchesSensorType(reading.sensorType, 'ICA');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _sensorLabel(context),
                      style: const TextStyle(
                        fontSize: 12,
                        color: kTextSecondary,
                      ),
                    ),
                    Text(
                      _formattedTime(context),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: kNavy,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isAlert
                      ? const Color(0xFFFEE2E2)
                      : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isAlert
                      ? context.tr('operator.statusAlert')
                      : context.tr('operator.statusStable'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isAlert ? kError : kSuccess,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _ValueTile(
                icon: Icons.thermostat_outlined,
                value: isTemp ? '${reading.value.toStringAsFixed(2)}°C' : '--',
                label: context.tr('operator.shortTemp').toUpperCase(),
                alert: isAlert && isTemp,
              ),
              _ValueTile(
                icon: Icons.water_outlined,
                value: isTurb ? '${reading.value.toStringAsFixed(2)} NTU' : '--',
                label: context.tr('operator.shortTurb').toUpperCase(),
                alert: isAlert && isTurb,
              ),
              _ValueTile(
                icon: Icons.science_outlined,
                value: isPh ? reading.value.toStringAsFixed(2) : '--',
                label: context.tr('common.ph').toUpperCase(),
                alert: isAlert && isPh,
              ),
              _ValueTile(
                icon: Icons.analytics_outlined,
                value: isIca ? reading.value.toStringAsFixed(1) : '--',
                label: context.tr('operator.shortIca').toUpperCase(),
                alert: isAlert && isIca,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ValueTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final bool alert;

  const _ValueTile({
    required this.icon,
    required this.value,
    required this.label,
    this.alert = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: alert ? const Color(0xFFFEE2E2) : kBackground,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Icon(icon, size: 16, color: alert ? kError : kTextSecondary),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: alert ? kError : kNavy,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: kTextSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadMoreButton extends StatelessWidget {
  final VoidCallback onTap;
  const _LoadMoreButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.tr('operator.loadMore'),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: kSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: kBorder, width: 1.5),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.refresh, size: 16, color: kTextSecondary),
              const SizedBox(width: 8),
              Text(
                context.tr('operator.loadMore'),
                style: const TextStyle(
                  fontSize: 14,
                  color: kTextSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
