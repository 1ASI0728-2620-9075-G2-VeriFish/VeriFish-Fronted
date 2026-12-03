import 'package:flutter/material.dart';
import '../../../config/theme.dart';
import '../../../domain/forecast.dart';
import '../../../domain/maintenance.dart';
import '../../../infrastructure/api_error.dart';
import '../../../infrastructure/maintenance_service.dart';
import '../../../l10n/app_localizations.dart';

const _forecastStaleAfter = Duration(minutes: 15);

String _two(int n) => n.toString().padLeft(2, '0');

String _clock(DateTime time) {
  final local = time.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

String _dayAndClock(DateTime time) {
  final local = time.toLocal();
  return '${_two(local.day)}/${_two(local.month)} ${_clock(local)}';
}

String maintenanceTypeLabel(BuildContext context, MaintenanceType type) =>
    switch (type) {
      MaintenanceType.waterChange =>
        context.tr('operator.maintenanceWaterChange'),
      MaintenanceType.filterCleaning =>
        context.tr('operator.maintenanceFilterCleaning'),
      MaintenanceType.other => context.tr('operator.maintenanceOther'),
    };

IconData maintenanceTypeIcon(MaintenanceType type) => switch (type) {
  MaintenanceType.waterChange => Icons.water_drop_outlined,
  MaintenanceType.filterCleaning => Icons.cleaning_services_outlined,
  MaintenanceType.other => Icons.build_outlined,
};

/// Operator pond care card combining M6 (estimated next review from pH forecast)
/// and M8 (two-tap maintenance recording and maintenance history).
class OperatorPondCareSection extends StatefulWidget {
  final int pondId;
  final PhForecast forecast;
  final List<MaintenanceRecord> maintenanceHistory;
  final Future<void> Function() onMaintenanceRecorded;

  const OperatorPondCareSection({
    super.key,
    required this.pondId,
    required this.forecast,
    required this.maintenanceHistory,
    required this.onMaintenanceRecorded,
  });

  @override
  State<OperatorPondCareSection> createState() =>
      _OperatorPondCareSectionState();
}

class _OperatorPondCareSectionState extends State<OperatorPondCareSection> {
  bool _saving = false;

  /// Two-tap maintenance flow:
  /// Tap 1: open bottom sheet ("Registrar mantenimiento").
  /// Tap 2: tap one of the care types to save immediately (optional notes supported).
  Future<void> _openTwoTapMaintenanceSheet() async {
    if (_saving) return;
    final selection = await showModalBottomSheet<(MaintenanceType, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _TwoTapMaintenanceSheet(),
    );
    if (selection == null || !mounted) return;

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final savedText = context.tr(
      'operator.maintenanceSaved',
      {'type': maintenanceTypeLabel(context, selection.$1)},
    );
    final errorFallback = context.tr('operator.maintenanceError');
    try {
      await recordMaintenance(
        widget.pondId,
        type: selection.$1,
        notes: selection.$2,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(savedText),
          backgroundColor: kSuccess,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      await widget.onMaintenanceRecorded();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(apiErrorMessage(e, fallback: errorFallback)),
          backgroundColor: kError,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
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
              const Icon(Icons.event_available_outlined, color: kNavy, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr('operator.nextReview'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: kNavy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildForecastSummary(context),
          const Divider(height: 28),
          Text(
            context.tr('operator.maintenanceTitle'),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: kNavy,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _openTwoTapMaintenanceSheet,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.build_outlined, size: 18),
              label: Text(context.tr('operator.addMaintenance')),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimary,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (widget.maintenanceHistory.isEmpty)
            Text(
              context.tr('operator.maintenanceEmpty'),
              style: const TextStyle(fontSize: 13, color: kTextSecondary),
            )
          else
            ...widget.maintenanceHistory.take(5).map(
                  (record) => _MaintenanceRow(record: record),
                ),
        ],
      ),
    );
  }

  Widget _buildForecastSummary(BuildContext context) {
    final forecast = widget.forecast;
    if (!forecast.hasData) {
      return _ForecastBanner(
        icon: Icons.hourglass_empty_rounded,
        color: kTextSecondary,
        bgColor: kBackground,
        headline: context.tr('operator.forecastNoDataTitle'),
        detail: context.tr('operator.forecastNoDataDetail'),
      );
    }

    final now = DateTime.now();
    final measuredAt = DateTime.tryParse(forecast.measuredAt ?? '');
    final calculated = measuredAt == null
        ? ''
        : context.tr(
            'operator.forecastCalculatedAt',
            {'time': _dayAndClock(measuredAt)},
          );

    final lastCare = widget.maintenanceHistory.isEmpty
        ? null
        : DateTime.tryParse(widget.maintenanceHistory.first.performedAt);

    if (measuredAt != null && lastCare != null && lastCare.isAfter(measuredAt)) {
      return _ForecastBanner(
        icon: Icons.autorenew_rounded,
        color: kPrimaryDark,
        bgColor: kPrimary.withValues(alpha: 0.08),
        headline: context.tr('operator.forecastRestartTitle'),
        detail: context.tr('operator.forecastRestartDetail'),
      );
    }

    if (measuredAt != null && now.difference(measuredAt) > _forecastStaleAfter) {
      return _ForecastBanner(
        icon: Icons.history_rounded,
        color: kTextSecondary,
        bgColor: kBackground,
        headline: context.tr('operator.forecastStaleTitle'),
        detail: context
            .tr('operator.forecastStaleDetail', {'time': calculated})
            .trim(),
      );
    }

    final observed = forecast.observedPh?.toStringAsFixed(2) ?? '--';
    if (!forecast.preventive) {
      final predicted = forecast.predictedPh?.toStringAsFixed(2) ?? '--';
      return _ForecastBanner(
        icon: Icons.check_circle_outline_rounded,
        color: kSuccess,
        bgColor: const Color(0xFFDCFCE7).withValues(alpha: 0.5),
        headline: context.tr('operator.forecastSafeTitle'),
        detail: context.tr('operator.forecastSafeDetail', {
          'observed': observed,
          'predicted': predicted,
          'time': calculated,
        }).trim(),
      );
    }

    final target = DateTime.tryParse(forecast.targetAt ?? '');
    final headline = target == null
        ? context.tr('operator.forecastCheckSoon')
        : target.isAfter(now)
            ? context.tr(
                'operator.forecastCheckBefore',
                {'time': _clock(target)},
              )
            : context.tr('operator.forecastCheckNow');

    final bound = forecast.limitType == 'MIN'
        ? context.tr('operator.boundMin')
        : context.tr('operator.boundMax');

    final detail = forecast.limit != null
        ? context.tr('operator.forecastCrossDetail', {
            'bound': bound,
            'limit': forecast.limit!.toStringAsFixed(2),
            'observed': observed,
            'time': calculated,
          }).trim()
        : context.tr('operator.forecastCrossGeneric', {
            'observed': observed,
            'time': calculated,
          }).trim();

    return _ForecastBanner(
      icon: Icons.schedule_rounded,
      color: kWarning,
      bgColor: const Color(0xFFFFFBEB),
      badgeLabel: context.tr('operator.preventiveBadge'),
      headline: headline,
      detail: detail,
    );
  }
}

class _ForecastBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color bgColor;
  final String? badgeLabel;
  final String headline;
  final String detail;

  const _ForecastBanner({
    required this.icon,
    required this.color,
    required this.bgColor,
    this.badgeLabel,
    required this.headline,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badgeLabel != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      badgeLabel!,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  headline,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: color == kTextSecondary ? kNavy : color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 12,
                    color: kTextSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MaintenanceRow extends StatelessWidget {
  final MaintenanceRecord record;
  const _MaintenanceRow({required this.record});

  @override
  Widget build(BuildContext context) {
    final parsed = DateTime.tryParse(record.performedAt);
    final when = parsed != null ? _dayAndClock(parsed) : record.performedAt;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kBackground,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            maintenanceTypeIcon(record.type),
            size: 18,
            color: kPrimaryDark,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        maintenanceTypeLabel(context, record.type),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kNavy,
                        ),
                      ),
                    ),
                    Text(
                      when,
                      style: const TextStyle(
                        fontSize: 11,
                        color: kTextSecondary,
                      ),
                    ),
                  ],
                ),
                if (record.notes.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    record.notes,
                    style: const TextStyle(
                      fontSize: 12,
                      color: kTextSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TwoTapMaintenanceSheet extends StatefulWidget {
  const _TwoTapMaintenanceSheet();

  @override
  State<_TwoTapMaintenanceSheet> createState() =>
      _TwoTapMaintenanceSheetState();
}

class _TwoTapMaintenanceSheetState extends State<_TwoTapMaintenanceSheet> {
  final _notesCtrl = TextEditingController();

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  void _select(MaintenanceType type) {
    Navigator.of(context).pop((type, _notesCtrl.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('operator.addMaintenance'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: kNavy,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('common.cancel'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.close, color: kTextSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Text(
                context.tr('operator.maintenancePickHint'),
                style: const TextStyle(fontSize: 13, color: kTextSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                maxLength: 200,
                decoration: InputDecoration(
                  hintText: context.tr('operator.maintenanceNotesHint'),
                  filled: true,
                  fillColor: kBackground,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kBorder),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              for (final type in MaintenanceType.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _select(type),
                      icon: Icon(
                        maintenanceTypeIcon(type),
                        size: 20,
                        color: kPrimary,
                      ),
                      label: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          maintenanceTypeLabel(context, type),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: kNavy,
                          ),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 52),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        side: const BorderSide(color: kBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
