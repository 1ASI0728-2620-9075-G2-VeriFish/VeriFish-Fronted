import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../config/theme.dart';
import '../../../domain/equipment.dart';
import '../../../domain/equipment_command.dart';
import '../../../infrastructure/api_error.dart';
import '../../../infrastructure/auth_provider.dart';
import '../../../infrastructure/equipment_service.dart';
import '../../../infrastructure/pond_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/operator_layout.dart';
import 'operator_state_views.dart';

class OperatorEquipmentPage extends StatefulWidget {
  /// Polling interval while an actuator command is pending. Overridable in tests.
  final Duration pollInterval;

  const OperatorEquipmentPage({
    super.key,
    this.pollInterval = const Duration(seconds: 4),
  });

  @override
  State<OperatorEquipmentPage> createState() => _OperatorEquipmentPageState();
}

class _OperatorEquipmentPageState extends State<OperatorEquipmentPage> {
  List<Equipment> _equipment = [];
  Map<int, String> _pondNames = {};
  Map<int, List<EquipmentCommand>> _commandsByPond = {};
  final Set<int> _sendingIds = {};
  bool _loading = true;
  bool _offline = false;
  String? _error;

  Timer? _pollTimer;
  int _pollAttempts = 0;
  static const _maxPollAttempts = 15;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final userId = context.read<AuthProvider>().user?.id ?? 0;
    setState(() {
      _loading = true;
      _offline = false;
      _error = null;
    });
    try {
      final items = await getEquipment();
      final Map<int, String> pondNames = {};
      try {
        final ponds = await getPondsByOperator(userId);
        for (final p in ponds) {
          pondNames[p.id] = p.name;
        }
      } catch (_) {}

      final pondIds = <int>{
        ...pondNames.keys,
        ...items.map((e) => e.pondId).whereType<int>(),
      };

      final Map<int, List<EquipmentCommand>> commandsByPond = {};
      await Future.wait(pondIds.map((pid) async {
        commandsByPond[pid] = await getPondCommands(pid);
      }));

      if (mounted) {
        setState(() {
          _equipment = items;
          _pondNames = pondNames;
          _commandsByPond = commandsByPond;
          _loading = false;
        });
        _syncPolling();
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
                fallback: context.tr('operator.loadErrorEquipment'),
              );
      });
    }
  }

  bool get _hasPendingCommands => _commandsByPond.values.any(
        (list) => list.any((c) => c.status == CommandStatus.pending),
      );

  void _syncPolling() {
    if (!_hasPendingCommands) {
      _pollTimer?.cancel();
      _pollTimer = null;
      _pollAttempts = 0;
      return;
    }
    if (_pollTimer != null && _pollTimer!.isActive) return;

    _pollAttempts = 0;
    _pollTimer = Timer.periodic(widget.pollInterval, (_) async {
      _pollAttempts++;
      if (!mounted || _pollAttempts > _maxPollAttempts) {
        _pollTimer?.cancel();
        _pollTimer = null;
        return;
      }
      await _refreshCommands();
    });
  }

  Future<void> _refreshCommands() async {
    final pondIds = <int>{
      ..._pondNames.keys,
      ..._equipment.map((e) => e.pondId).whereType<int>(),
    };
    if (pondIds.isEmpty) return;
    final Map<int, List<EquipmentCommand>> updated = {};
    await Future.wait(pondIds.map((pid) async {
      updated[pid] = await getPondCommands(pid);
    }));
    if (!mounted) return;
    setState(() {
      _commandsByPond = updated;
    });
    _syncPolling();
  }

  Future<void> _activateActuator(Equipment eq) async {
    if (_sendingIds.contains(eq.id)) return;
    setState(() => _sendingIds.add(eq.id));
    try {
      final created = await activateActuator(eq.id);
      if (!mounted) return;

      final pondId = eq.pondId;
      if (pondId != null) {
        final optimistic = created ??
            EquipmentCommand(
              commandId: 'local-${DateTime.now().millisecondsSinceEpoch}',
              command: eq.name,
              status: CommandStatus.pending,
              createdAt: DateTime.now().toUtc().toIso8601String(),
            );
        final current = List<EquipmentCommand>.from(
          _commandsByPond[pondId] ?? const [],
        );
        current.removeWhere(
          (c) => optimistic.commandId.isNotEmpty && c.commandId == optimistic.commandId,
        );
        current.insert(0, optimistic);
        setState(() {
          _commandsByPond[pondId] = current;
        });
        _syncPolling();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('operator.orderQueued', {'name': eq.name})),
          backgroundColor: kSuccess,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            apiErrorMessage(
              e,
              fallback: context.tr('operator.orderError'),
            ),
          ),
          backgroundColor: kError,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) setState(() => _sendingIds.remove(eq.id));
    }
  }

  List<_PondCommandItem> get _allRecentCommands {
    final items = <_PondCommandItem>[];
    _commandsByPond.forEach((pondId, commands) {
      final pondName = _pondNames[pondId];
      for (final cmd in commands) {
        items.add(_PondCommandItem(pondId: pondId, pondName: pondName, command: cmd));
      }
    });
    items.sort((a, b) => b.command.createdAt.compareTo(a.command.createdAt));
    return items.take(10).toList();
  }

  @override
  Widget build(BuildContext context) {
    final sensors = _equipment.where((e) => e.isSensor).toList();
    final actuators = _equipment.where((e) => !e.isSensor).toList();

    return OperatorLayout(
      currentRoute: '/op/equipment',
      child: SafeArea(
        child: Column(
          children: [
            Container(
              color: kSurface,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Row(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      context.tr('operator.equipmentTitle'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: kNavy,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!_loading && _equipment.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: kPrimary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        context.tr(
                          'operator.equipmentCount',
                          {'count': _equipment.length},
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          color: kPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: _buildBody(context, actuators, sensors)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    List<Equipment> actuators,
    List<Equipment> sensors,
  ) {
    if (_loading) return const OperatorLoadingView();
    if (_offline) return OperatorStateView.offline(context, onRetry: _load);
    if (_error != null) {
      return OperatorStateView.error(
        context,
        message: _error!,
        onRetry: _load,
      );
    }

    if (_equipment.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 80),
            OperatorStateView(
              icon: Icons.build_outlined,
              iconColor: kPrimary,
              title: context.tr('operator.noEquipment'),
              onRetry: _load,
            ),
          ],
        ),
      );
    }

    final recentCommands = _allRecentCommands;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (actuators.isNotEmpty) ...[
            _SectionHeader(
              label: context.tr('operator.actuators'),
              count: actuators.length,
            ),
            const SizedBox(height: 8),
            ...actuators.map((e) {
              final pondCommands = e.pondId != null
                  ? (_commandsByPond[e.pondId!] ?? const <EquipmentCommand>[])
                  : const <EquipmentCommand>[];
              return _ActuatorCard(
                equipment: e,
                pondName: e.pondId != null ? _pondNames[e.pondId!] : null,
                latestCommand:
                    pondCommands.isNotEmpty ? pondCommands.first : null,
                sending: _sendingIds.contains(e.id),
                onActivate: () => _activateActuator(e),
              );
            }),
            const SizedBox(height: 16),
          ],
          _SectionHeader(
            label: context.tr('operator.recentOrders'),
            count: recentCommands.length,
          ),
          const SizedBox(height: 8),
          if (recentCommands.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kBorder),
              ),
              child: Text(
                context.tr('operator.noRecentOrders'),
                style: const TextStyle(fontSize: 13, color: kTextSecondary),
              ),
            )
          else
            ...recentCommands.map((item) => _CommandRow(item: item)),
          const SizedBox(height: 16),
          if (sensors.isNotEmpty) ...[
            _SectionHeader(
              label: context.tr('operator.sensors'),
              count: sensors.length,
            ),
            const SizedBox(height: 8),
            ...sensors.map(
              (e) => _SensorCard(
                equipment: e,
                pondName: e.pondId != null ? _pondNames[e.pondId!] : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PondCommandItem {
  final int pondId;
  final String? pondName;
  final EquipmentCommand command;

  const _PondCommandItem({
    required this.pondId,
    required this.pondName,
    required this.command,
  });
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final int count;
  const _SectionHeader({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: kNavy,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: kBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kBorder),
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              fontSize: 11,
              color: kTextSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _CommandStatusChip extends StatelessWidget {
  final CommandStatus status;
  const _CommandStatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final (String label, Color color, IconData icon) = switch (status) {
      CommandStatus.pending => (
        context.tr('operator.cmdPending'),
        kWarning,
        Icons.schedule,
      ),
      CommandStatus.executed => (
        context.tr('operator.cmdExecuted'),
        kSuccess,
        Icons.check_circle_outline,
      ),
      CommandStatus.failed => (
        context.tr('operator.cmdFailed'),
        kError,
        Icons.error_outline,
      ),
      CommandStatus.expired => (
        context.tr('operator.cmdExpired'),
        kTextSecondary,
        Icons.timer_off_outlined,
      ),
      CommandStatus.unknown => (
        context.tr('operator.cmdUnknown'),
        kTextSecondary,
        Icons.help_outline,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActuatorCard extends StatelessWidget {
  final Equipment equipment;
  final String? pondName;
  final EquipmentCommand? latestCommand;
  final bool sending;
  final VoidCallback onActivate;

  const _ActuatorCard({
    required this.equipment,
    required this.pondName,
    required this.latestCommand,
    required this.sending,
    required this.onActivate,
  });

  Color get _statusColor => equipment.isLinked ? kSuccess : kTextSecondary;

  @override
  Widget build(BuildContext context) {
    final statusLabel =
        equipment.isLinked ? context.tr('operator.linked') : equipment.status;
    final pondLabel = pondName ??
        (equipment.pondId != null
            ? context.tr('operator.pondFallback', {'id': equipment.pondId!})
            : null);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: kPrimary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.settings_remote_outlined,
                  color: kPrimary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      equipment.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: kNavy,
                      ),
                    ),
                    Text(
                      pondLabel != null
                          ? '${equipment.physicalCode} · $pondLabel'
                          : equipment.physicalCode,
                      style: const TextStyle(
                        fontSize: 12,
                        color: kTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _statusColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          if (latestCommand != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                _CommandStatusChip(status: latestCommand!.status),
                const SizedBox(width: 8),
                if (latestCommand!.createdAt.isNotEmpty)
                  Text(
                    formatRelativeTimestamp(context, latestCommand!.createdAt),
                    style: const TextStyle(fontSize: 11, color: kTextSecondary),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.bolt, size: 16, color: Colors.white),
              label: Text(
                sending
                    ? context.tr('operator.sendingOrder')
                    : context.tr('operator.sendOrder'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimary,
                minimumSize: const Size(double.infinity, 48),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: sending ? null : onActivate,
            ),
          ),
        ],
      ),
    );
  }
}

class _CommandRow extends StatelessWidget {
  final _PondCommandItem item;
  const _CommandRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final pondLabel = item.pondName ??
        context.tr('operator.pondFallback', {'id': item.pondId});
    final time = formatRelativeTimestamp(context, item.command.createdAt);
    final cmdTitle = item.command.command.isNotEmpty
        ? item.command.command
        : item.command.commandId;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cmdTitle,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: kNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  time.isNotEmpty ? '$pondLabel · $time' : pondLabel,
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          _CommandStatusChip(status: item.command.status),
        ],
      ),
    );
  }
}

class _SensorCard extends StatelessWidget {
  final Equipment equipment;
  final String? pondName;

  const _SensorCard({required this.equipment, required this.pondName});

  Color get _statusColor => equipment.isLinked ? kSuccess : kTextSecondary;

  @override
  Widget build(BuildContext context) {
    final statusLabel =
        equipment.isLinked ? context.tr('operator.linked') : equipment.status;
    final pondLabel = pondName ??
        (equipment.pondId != null
            ? context.tr('operator.pondFallback', {'id': equipment.pondId!})
            : null);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: kSuccess.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.sensors, color: kSuccess, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  equipment.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kNavy,
                  ),
                ),
                Text(
                  pondLabel != null
                      ? '${equipment.physicalCode} · $pondLabel'
                      : equipment.physicalCode,
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: _statusColor,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
