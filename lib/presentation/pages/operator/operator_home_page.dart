import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../config/theme.dart';
import '../../../domain/pond.dart';
import '../../../domain/threshold.dart' as domain;
import '../../../infrastructure/api_error.dart';
import '../../../infrastructure/auth_provider.dart';
import '../../../infrastructure/farm_service.dart';
import '../../../infrastructure/notification_service.dart';
import '../../../infrastructure/pond_service.dart';
import '../../../infrastructure/threshold_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/operator_layout.dart';
import 'operator_state_views.dart';

class OperatorHomePage extends StatefulWidget {
  const OperatorHomePage({super.key});

  @override
  State<OperatorHomePage> createState() => _OperatorHomePageState();
}

class _OperatorHomePageState extends State<OperatorHomePage> {
  Farm? _farm;
  List<Pond> _ponds = [];
  Map<int, List<SensorReading>> _telemetry = {};
  Map<String, domain.Threshold?> _thresholds = {};
  int _alertCount = 0;
  bool _loading = true;
  bool _offline = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = context.read<AuthProvider>().user?.id ?? 0;
    setState(() {
      _loading = true;
      _offline = false;
      _error = null;
    });
    try {
      final ponds = await getPondsByOperator(userId);
      Farm? farm;
      try {
        farm = await getUserFarm();
      } catch (_) {}

      var alertCount = 0;
      try {
        final notifs = await getNotifications(userId);
        alertCount = notifs.length;
      } catch (_) {}

      final Map<int, List<SensorReading>> telem = {};
      await Future.wait(ponds.map((p) async {
        telem[p.id] = await getTelemetryStatus(p.id);
      }));

      final species = ponds.map((p) => p.species).toSet();
      final Map<String, domain.Threshold?> thresholds = {};
      await Future.wait(species.map((s) async {
        thresholds[s] = await getThresholds(s);
      }));

      if (mounted) {
        setState(() {
          _farm = farm;
          _ponds = ponds;
          _telemetry = telem;
          _thresholds = thresholds;
          _alertCount = alertCount;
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
                fallback: context.tr('operator.loadErrorPonds'),
              );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return OperatorLayout(
      currentRoute: '/op/home',
      child: SafeArea(
        child: Column(
          children: [
            _OpHeader(
              firstName: user?.firstName ?? '',
              hasAlerts: _alertCount > 0,
              onAlerts: () => context.go('/op/alerts'),
            ),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const OperatorLoadingView();
    }
    if (_offline) {
      return OperatorStateView.offline(context, onRetry: _load);
    }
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
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        children: [
          Semantics(
            header: true,
            child: Text(
              context.tr('operator.myPonds'),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: kNavy,
              ),
            ),
          ),
          const SizedBox(height: 4),
          if (_farm != null)
            Text(
              context.tr('operator.farmStatus', {'farm': _farm!.name}),
              style: const TextStyle(fontSize: 14, color: kTextSecondary),
            ),
          const SizedBox(height: 16),
          if (_ponds.isEmpty)
            OperatorStateView(
              icon: Icons.water_outlined,
              iconColor: kPrimary,
              title: context.tr('operator.noPonds'),
              subtitle: context.tr('operator.noPondsHint'),
              onRetry: _load,
            )
          else
            ..._ponds.map(
              (p) => _PondCard(
                pond: p,
                readings: _telemetry[p.id] ?? const [],
                threshold: _thresholds[p.species],
                onTap: () => context.go('/op/pond/${p.id}'),
              ),
            ),
        ],
      ),
    );
  }
}

class _OpHeader extends StatelessWidget {
  final String firstName;
  final bool hasAlerts;
  final VoidCallback onAlerts;

  const _OpHeader({
    required this.firstName,
    required this.hasAlerts,
    required this.onAlerts,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: kSurface,
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'YakuControl',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: kNavy,
                ),
              ),
              Text(
                context.tr('operator.greeting', {'name': firstName}),
                style: const TextStyle(fontSize: 14, color: kTextSecondary),
              ),
            ],
          ),
          const Spacer(),
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                tooltip: context.tr('operator.tabAlerts'),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(
                  Icons.notifications_outlined,
                  color: kNavy,
                  size: 26,
                ),
                onPressed: onAlerts,
              ),
              if (hasAlerts)
                Positioned(
                  right: 10,
                  top: 10,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: kError,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PondCard extends StatelessWidget {
  final Pond pond;
  final List<SensorReading> readings;
  final domain.Threshold? threshold;
  final VoidCallback onTap;

  const _PondCard({
    required this.pond,
    required this.readings,
    required this.threshold,
    required this.onTap,
  });

  SensorReading? _get(String key) => findSensorReading(readings, key);

  bool get _tempAlert {
    final t = _get('TEMP');
    if (t == null) return false;
    final min = threshold?.minTemperature ?? 20.0;
    final max = threshold?.maxTemperature ?? 30.0;
    return t.value < min || t.value > max;
  }

  bool get _turbAlert {
    final turb = _get('TURB');
    if (turb == null) return false;
    final min = threshold?.minTurbidity ?? 0.0;
    final max = threshold?.maxTurbidity ?? 5.0;
    return turb.value < min || turb.value > max;
  }

  bool get _phAlert {
    final ph = _get('PH');
    if (ph == null) return false;
    final min = threshold?.minPh ?? 6.5;
    final max = threshold?.maxPh ?? 8.0;
    return ph.value < min || ph.value > max;
  }

  bool get _icaAlert {
    final ica = _get('ICA');
    if (ica == null) return false;
    final min = threshold?.ica ?? 40.0;
    return ica.value < min;
  }

  bool get _hasAnyReading =>
      _get('TEMP') != null ||
      _get('TURB') != null ||
      _get('PH') != null ||
      _get('ICA') != null;

  bool get _isAlert => _tempAlert || _turbAlert || _phAlert || _icaAlert;

  String _lastReadingText(BuildContext context) {
    if (readings.isEmpty) return context.tr('common.noData');
    final parsed = readings
        .map((r) => (raw: r.timestamp, dt: DateTime.tryParse(r.timestamp)?.toLocal()))
        .where((e) => e.dt != null)
        .toList();
    if (parsed.isEmpty) return context.tr('common.noData');
    parsed.sort((a, b) => b.dt!.compareTo(a.dt!));
    final rel = formatRelativeTimestamp(context, parsed.first.raw);
    if (rel.isEmpty) return context.tr('common.noData');
    return context.tr('operator.lastReading', {'time': rel});
  }

  @override
  Widget build(BuildContext context) {
    final temp = _get('TEMP');
    final turb = _get('TURB');
    final ph = _get('PH');
    final ica = _get('ICA');

    final Color badgeBg;
    final Color badgeFg;
    final IconData badgeIcon;
    final String badgeText;

    if (!_hasAnyReading) {
      badgeBg = kBackground;
      badgeFg = kTextSecondary;
      badgeIcon = Icons.info_outline;
      badgeText = context.tr('operator.statusNoData');
    } else if (_isAlert) {
      badgeBg = const Color(0xFFFEE2E2);
      badgeFg = kError;
      badgeIcon = Icons.warning_rounded;
      badgeText = context.tr('operator.statusAlert');
    } else {
      badgeBg = const Color(0xFFDCFCE7);
      badgeFg = kSuccess;
      badgeIcon = Icons.check_circle;
      badgeText = context.tr('operator.statusNormal');
    }

    return Semantics(
      button: true,
      label: '${pond.name}, $badgeText',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _isAlert ? kError.withValues(alpha: 0.4) : kBorder),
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
                            pond.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: kNavy,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _lastReadingText(context),
                            style: const TextStyle(
                              fontSize: 12,
                              color: kTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(badgeIcon, size: 14, color: badgeFg),
                          const SizedBox(width: 4),
                          Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: badgeFg,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _SensorTile(
                      icon: Icons.science_outlined,
                      label: context.tr('common.ph'),
                      value: ph != null ? ph.value.toStringAsFixed(2) : '--',
                      alert: _phAlert,
                    ),
                    const SizedBox(width: 6),
                    _SensorTile(
                      icon: Icons.thermostat_outlined,
                      label: context.tr('operator.shortTemp'),
                      value: temp != null
                          ? '${temp.value.toStringAsFixed(1)}°C'
                          : '--',
                      alert: _tempAlert,
                    ),
                    const SizedBox(width: 6),
                    _SensorTile(
                      icon: Icons.water_outlined,
                      label: context.tr('operator.shortTurb'),
                      value: turb != null
                          ? turb.value.toStringAsFixed(1)
                          : '--',
                      alert: _turbAlert,
                    ),
                    const SizedBox(width: 6),
                    _SensorTile(
                      icon: Icons.analytics_outlined,
                      label: context.tr('operator.shortIca'),
                      value: ica != null ? ica.value.toStringAsFixed(0) : '--',
                      alert: _icaAlert,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SensorTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool alert;

  const _SensorTile({
    required this.icon,
    required this.label,
    required this.value,
    this.alert = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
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
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: alert ? kError : kNavy,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: kTextSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
