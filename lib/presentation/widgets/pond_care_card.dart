import 'dart:async';

import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../domain/forecast.dart';
import '../../domain/maintenance.dart';
import '../../infrastructure/api_error.dart';
import '../../infrastructure/forecast_service.dart';
import '../../infrastructure/maintenance_service.dart';

/// A forecast older than this no longer says anything about the pond.
const _staleAfter = Duration(minutes: 15);

String _typeLabel(MaintenanceType type) => switch (type) {
      MaintenanceType.waterChange => 'Cambio de agua',
      MaintenanceType.filterCleaning => 'Limpieza de filtro',
      MaintenanceType.other => 'Otro cuidado',
    };

String _two(int n) => n.toString().padLeft(2, '0');

String _clock(DateTime time) {
  final local = time.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

String _dayAndClock(DateTime time) {
  final local = time.toLocal();
  return '${_two(local.day)}/${_two(local.month)} ${_clock(local)}';
}

/// Next review of a pond according to the pH forecast, and its maintenance log.
class PondCareCard extends StatefulWidget {
  final int pondId;
  const PondCareCard({super.key, required this.pondId});

  @override
  State<PondCareCard> createState() => _PondCareCardState();
}

class _PondCareCardState extends State<PondCareCard> {
  PhForecast _forecast = PhForecast.noData;
  List<MaintenanceRecord> _history = [];
  String? _error;
  bool _loading = true;
  Timer? _liveTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // New forecasts and maintenance records appear without reloading the page.
    _liveTimer = Timer.periodic(const Duration(seconds: 15), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (silent && (_loading || !mounted)) return;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final forecast = await getPhForecast(widget.pondId);
      final history = await getMaintenance(widget.pondId);
      if (!mounted) return;
      setState(() {
        _forecast = forecast;
        _history = history;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || silent) return;
      setState(() {
        _error = apiErrorMessage(error,
            fallback: 'No se pudo consultar el pronóstico del estanque.');
        _loading = false;
      });
    }
  }

  Future<void> _register() async {
    final entry = await showDialog<(MaintenanceType, String)>(
      context: context,
      builder: (_) => const _MaintenanceDialog(),
    );
    if (entry == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await recordMaintenance(widget.pondId, type: entry.$1, notes: entry.$2);
      if (mounted) await _load();
    } catch (error) {
      messenger.showSnackBar(SnackBar(
        content: Text(apiErrorMessage(error,
            fallback: 'No se pudo registrar el mantenimiento.')),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
            child: Text('Próxima revisión estimada',
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.bold, color: kNavy)),
          ),
          IconButton(
            tooltip: 'Actualizar pronóstico',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh, size: 18),
          ),
        ]),
        const SizedBox(height: 8),
        if (_loading)
          const Center(child: CircularProgressIndicator(color: kPrimary))
        else if (_error != null)
          Text(_error!, style: const TextStyle(fontSize: 13, color: kError))
        else ...[
          _forecastSummary(),
          const Divider(height: 28),
          ..._maintenanceLog(),
        ],
      ]),
    );
  }

  Widget _forecastSummary() {
    final forecast = _forecast;
    if (!forecast.hasData) {
      return const _Summary(
        icon: Icons.hourglass_empty,
        color: kTextSecondary,
        headline: 'Todavía no hay pronóstico',
        detail:
            'El Edge lo envía después de unos minutos de lecturas de pH.',
      );
    }
    final now = DateTime.now();
    final measuredAt = DateTime.tryParse(forecast.measuredAt ?? '');
    final calculated = measuredAt == null
        ? ''
        : 'Calculado: ${_dayAndClock(measuredAt)}';
    final lastCare = _history.isEmpty
        ? null
        : DateTime.tryParse(_history.first.performedAt);

    if (measuredAt != null && lastCare != null && lastCare.isAfter(measuredAt)) {
      return const _Summary(
        icon: Icons.autorenew,
        color: kTextSecondary,
        headline: 'Esperando un nuevo pronóstico',
        detail: 'El modelo se reinicia después de un mantenimiento.',
      );
    }
    if (measuredAt != null && now.difference(measuredAt) > _staleAfter) {
      return _Summary(
        icon: Icons.history,
        color: kTextSecondary,
        headline: 'Pronóstico desactualizado',
        detail: 'Revisa que el Edge esté conectado. $calculated',
      );
    }

    final observed = forecast.observedPh?.toStringAsFixed(2) ?? '--';
    if (!forecast.preventive) {
      final predicted = forecast.predictedPh?.toStringAsFixed(2) ?? '--';
      return _Summary(
        icon: Icons.check_circle_outline,
        color: kSuccess,
        headline: 'Sin riesgo de pH previsto',
        detail: 'pH actual $observed, previsto en 5 min $predicted. $calculated',
      );
    }
    final target = DateTime.tryParse(forecast.targetAt ?? '');
    final headline = target == null
        ? 'Revisar pronto'
        : target.isAfter(now)
            ? 'Revisar antes de las ${_clock(target)}'
            : 'Revisar ahora';
    final bound = forecast.limitType == 'MIN' ? 'mínimo' : 'máximo';
    final limit = forecast.limit == null
        ? 'El pH podría salir del rango permitido.'
        : 'El pH podría llegar al $bound (${forecast.limit!.toStringAsFixed(2)}).';
    return _Summary(
      icon: Icons.warning_amber_rounded,
      color: kWarning,
      headline: headline,
      detail: '$limit pH actual $observed. $calculated',
    );
  }

  List<Widget> _maintenanceLog() {
    return [
      Row(children: [
        const Expanded(
          child: Text('Mantenimientos',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: kNavy)),
        ),
        OutlinedButton.icon(
          onPressed: _register,
          icon: const Icon(Icons.build_outlined, size: 16),
          label: const Text('Registrar mantenimiento'),
        ),
      ]),
      const SizedBox(height: 8),
      if (_history.isEmpty)
        const Text('Sin mantenimientos registrados.',
            style: TextStyle(fontSize: 13, color: kTextSecondary))
      else
        for (final record in _history.take(3))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              [
                _dayAndClock(DateTime.parse(record.performedAt)),
                _typeLabel(record.type),
                if (record.notes.isNotEmpty) record.notes,
              ].join(' · '),
              style: const TextStyle(fontSize: 13, color: kTextPrimary),
            ),
          ),
    ];
  }
}

class _Summary extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String headline;
  final String detail;
  const _Summary(
      {required this.icon,
      required this.color,
      required this.headline,
      required this.detail});

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color, size: 22),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(headline,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 4),
          Text(detail,
              style: const TextStyle(fontSize: 12, color: kTextSecondary)),
        ]),
      ),
    ]);
  }
}

class _MaintenanceDialog extends StatefulWidget {
  const _MaintenanceDialog();

  @override
  State<_MaintenanceDialog> createState() => _MaintenanceDialogState();
}

class _MaintenanceDialogState extends State<_MaintenanceDialog> {
  final _notes = TextEditingController();
  MaintenanceType _type = MaintenanceType.waterChange;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Registrar mantenimiento',
          style: TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<MaintenanceType>(
            value: _type,
            decoration: const InputDecoration(
                labelText: 'Tipo', border: OutlineInputBorder()),
            items: [
              for (final type in MaintenanceType.values)
                DropdownMenuItem(value: type, child: Text(_typeLabel(type))),
            ],
            onChanged: (value) => setState(() => _type = value ?? _type),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(
                labelText: 'Notas (opcional)', border: OutlineInputBorder()),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        ElevatedButton(
          onPressed: () =>
              Navigator.pop(context, (_type, _notes.text.trim())),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
