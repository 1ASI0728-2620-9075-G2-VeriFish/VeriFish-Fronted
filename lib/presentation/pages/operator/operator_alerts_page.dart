import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../config/theme.dart';
import '../../../domain/notification.dart';
import '../../../infrastructure/api_error.dart';
import '../../../infrastructure/auth_provider.dart';
import '../../../infrastructure/notification_service.dart';
import '../../../infrastructure/pond_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/operator_layout.dart';
import 'operator_state_views.dart';

class OperatorAlertsPage extends StatefulWidget {
  const OperatorAlertsPage({super.key});

  @override
  State<OperatorAlertsPage> createState() => _OperatorAlertsPageState();
}

class _OperatorAlertsPageState extends State<OperatorAlertsPage> {
  List<AppNotification> _notifications = [];
  Map<int, String> _pondNames = {};
  bool _loading = true;
  bool _offline = false;
  bool _markingRead = false;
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
    _loadPondNames(userId);
    try {
      final notifs = await getNotifications(userId);
      if (mounted) {
        setState(() {
          _notifications = notifs;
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
                fallback: context.tr('operator.loadErrorAlerts'),
              );
      });
    }
  }

  /// Names are only a label, so alerts are still shown if this request fails.
  Future<void> _loadPondNames(int userId) async {
    try {
      final ponds = await getPondsByOperator(userId);
      if (mounted) {
        setState(() => _pondNames = {for (final p in ponds) p.id: p.name});
      }
    } catch (_) {}
  }

  Future<void> _markAllRead() async {
    if (_markingRead) return;
    final userId = context.read<AuthProvider>().user?.id ?? 0;
    setState(() => _markingRead = true);
    try {
      await markAllRead(userId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('operator.markedAllRead')),
          backgroundColor: kSuccess,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            apiErrorMessage(
              e,
              fallback: context.tr('operator.loadErrorAlerts'),
            ),
          ),
          backgroundColor: kError,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _markingRead = false);
    }
  }

  void _openPond(int pondId) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/op/pond/$pondId');
    }
  }

  bool _isToday(String timestamp) {
    try {
      final dt = DateTime.parse(timestamp).toLocal();
      final now = DateTime.now();
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    } catch (_) {
      return false;
    }
  }

  bool _isYesterday(String timestamp) {
    try {
      final dt = DateTime.parse(timestamp).toLocal();
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      return dt.year == yesterday.year &&
          dt.month == yesterday.month &&
          dt.day == yesterday.day;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;

    return OperatorLayout(
      currentRoute: '/op/alerts',
      child: SafeArea(
        child: Column(
          children: [
            Container(
              color: kSurface,
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('operator.alertsTitle'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: kNavy,
                          ),
                        ),
                        Text(
                          context.tr(
                            'operator.greeting',
                            {'name': user?.firstName ?? ''},
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            color: kTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_loading && _notifications.isNotEmpty)
                    TextButton(
                      onPressed: _markingRead ? null : _markAllRead,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: Text(
                        context.tr('operator.markAllRead'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: kSuccess,
                        ),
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

    final todayNotifs =
        _notifications.where((n) => _isToday(n.createdAt)).toList();
    final yesterdayNotifs =
        _notifications.where((n) => _isYesterday(n.createdAt)).toList();
    final olderNotifs = _notifications
        .where((n) => !_isToday(n.createdAt) && !_isYesterday(n.createdAt))
        .toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: _notifications.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                OperatorStateView(
                  icon: Icons.notifications_none_rounded,
                  iconColor: kPrimary,
                  title: context.tr('operator.noAlerts'),
                ),
              ],
            )
          : ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              children: [
                if (todayNotifs.isNotEmpty) ...[
                  Text(
                    context.tr('operator.today'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: kTextSecondary,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...todayNotifs.map(
                    (n) => _AlertCard(
                      notif: n,
                      pondName: _pondNames[n.pondId],
                      onTap: n.pondId != null ? () => _openPond(n.pondId!) : null,
                    ),
                  ),
                ],
                if (yesterdayNotifs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    context.tr('operator.yesterday'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: kTextSecondary,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...yesterdayNotifs.map(
                    (n) => _AlertCard(
                      notif: n,
                      pondName: _pondNames[n.pondId],
                      onTap: n.pondId != null ? () => _openPond(n.pondId!) : null,
                    ),
                  ),
                ],
                if (olderNotifs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    context.tr('operator.older'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: kTextSecondary,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...olderNotifs.map(
                    (n) => _AlertCard(
                      notif: n,
                      pondName: _pondNames[n.pondId],
                      onTap: n.pondId != null ? () => _openPond(n.pondId!) : null,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  final AppNotification notif;
  final String? pondName;
  final VoidCallback? onTap;

  const _AlertCard({
    required this.notif,
    this.pondName,
    this.onTap,
  });

  IconData get _sensorIcon => switch (notif.triggerSensorType) {
    'TEMPERATURE' => Icons.thermostat_outlined,
    'TURBIDITY' => Icons.water_drop_outlined,
    'PH' => Icons.science_outlined,
    _ => Icons.warning_amber_rounded,
  };

  String? _localizedSensor(BuildContext context) =>
      switch (notif.triggerSensorType) {
        'TEMPERATURE' => context.tr('common.temperature'),
        'TURBIDITY' => context.tr('common.turbidity'),
        'PH' => context.tr('common.ph'),
        'ICA' => context.tr('operator.shortIca'),
        _ => null,
      };

  String _localizedTitle(BuildContext context) {
    if (notif.isPreventive) return context.tr('operator.preventiveAlert');
    final severity = switch (notif.type.toUpperCase()) {
      'CRITICAL' => context.tr('operator.criticalBadge'),
      'WARNING' => context.tr('operator.priorityWarning'),
      _ => notif.type,
    };
    final sensor = _localizedSensor(context);
    if (sensor == null) return severity;
    return context.tr(
      'operator.alertWithSensor',
      {'severity': severity, 'sensor': sensor},
    );
  }

  _AlertStyle _style(BuildContext context) {
    final title = _localizedTitle(context);
    if (notif.isPreventive) {
      return _AlertStyle(
        barColor: kWarning,
        bgColor: const Color(0xFFFFFBEB),
        iconBg: const Color(0xFFFEF3C7),
        icon: Icons.schedule_rounded,
        iconColor: kWarning,
        title: title,
        subtitleHint: context.tr('operator.preventiveHint'),
        priority: context.tr('operator.preventiveBadge'),
        priorityIcon: Icons.schedule_outlined,
        priorityColor: const Color(0xFFB45309),
        priorityBg: const Color(0xFFFEF3C7),
      );
    }
    if (notif.isCritical) {
      return _AlertStyle(
        barColor: kError,
        bgColor: const Color(0xFFFEF2F2),
        iconBg: const Color(0xFFFEE2E2),
        icon: Icons.error_rounded,
        iconColor: kError,
        title: title,
        subtitleHint: context.tr('operator.criticalHint'),
        priority: context.tr('operator.criticalBadge'),
        priorityIcon: Icons.error_outline_rounded,
        priorityColor: kError,
        priorityBg: const Color(0xFFFEE2E2),
      );
    }
    if (notif.type.toUpperCase() == 'WARNING') {
      return _AlertStyle(
        barColor: kWarning,
        bgColor: const Color(0xFFFFFBEB),
        iconBg: const Color(0xFFFEF3C7),
        icon: _sensorIcon,
        iconColor: kWarning,
        title: title,
        subtitleHint: null,
        priority: context.tr('operator.priorityWarning'),
        priorityIcon: Icons.warning_amber_rounded,
        priorityColor: const Color(0xFFB45309),
        priorityBg: const Color(0xFFFEF3C7),
      );
    }

    return _AlertStyle(
      barColor: const Color(0xFFCBD5E1),
      bgColor: kSurface,
      iconBg: kBackground,
      icon: Icons.check_circle_outline,
      iconColor: kTextSecondary,
      title: title,
      subtitleHint: null,
      priority: null,
      priorityIcon: null,
      priorityColor: null,
      priorityBg: null,
    );
  }

  String get _formattedTime {
    try {
      final dt = DateTime.parse(notif.createdAt).toLocal();
      final m = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour < 12 ? 'AM' : 'PM';
      return '${dt.hour % 12 == 0 ? 12 : dt.hour % 12}:$m $period';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    final pondLabel = pondName ??
        (notif.pondId != null
            ? context.tr('operator.pondFallback', {'id': notif.pondId!})
            : null);

    return Semantics(
      button: onTap != null,
      container: true,
      label: '${s.title}. ${notif.message}',
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: s.bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kBorder),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: s.barColor,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(12),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: s.iconBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(s.icon, color: s.iconColor, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s.title,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: kNavy,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _formattedTime,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: kTextSecondary,
                                    ),
                                  ),
                                  if (notif.isCritical)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                          color: kError,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                notif.message,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: kTextSecondary,
                                  height: 1.4,
                                ),
                              ),
                              if (s.subtitleHint != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  s.subtitleHint!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: s.priorityColor ?? kTextSecondary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (pondLabel != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: kNavy,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        pondLabel,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  if (s.priority != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: s.priorityBg,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (s.priorityIcon != null) ...[
                                            Icon(
                                              s.priorityIcon,
                                              size: 13,
                                              color: s.priorityColor,
                                            ),
                                            const SizedBox(width: 4),
                                          ],
                                          Text(
                                            s.priority!,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: s.priorityColor,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (onTap != null)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          context.tr('operator.openPond'),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: kPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const Icon(
                                          Icons.chevron_right,
                                          size: 16,
                                          color: kPrimary,
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

class _AlertStyle {
  final Color barColor;
  final Color bgColor;
  final Color iconBg;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitleHint;
  final String? priority;
  final IconData? priorityIcon;
  final Color? priorityColor;
  final Color? priorityBg;

  const _AlertStyle({
    required this.barColor,
    required this.bgColor,
    required this.iconBg,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitleHint,
    required this.priority,
    required this.priorityIcon,
    required this.priorityColor,
    required this.priorityBg,
  });
}
