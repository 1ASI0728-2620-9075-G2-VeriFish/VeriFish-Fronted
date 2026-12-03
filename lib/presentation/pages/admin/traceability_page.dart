import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../config/public_urls.dart';
import '../../../config/theme.dart';
import '../../../domain/pond.dart';
import '../../../domain/traceability.dart';
import '../../../infrastructure/api_error.dart';
import '../../../infrastructure/auth_provider.dart';
import '../../../infrastructure/farm_service.dart';
import '../../../infrastructure/pond_service.dart';
import '../../../infrastructure/traceability_service.dart';
import '../../components/request_error.dart';
import '../../widgets/dashboard_layout.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _day(String utc) {
  final time = DateTime.tryParse(utc)?.toLocal();
  if (time == null) return '--';
  return '${_two(time.day)}/${_two(time.month)}/${time.year}';
}

String _statusLabel(BatchStatus status) => switch (status) {
      BatchStatus.active => 'En crianza',
      BatchStatus.harvested => 'Cosechado',
      BatchStatus.certified => 'Certificado',
    };

Color _statusColor(BatchStatus status) => switch (status) {
      BatchStatus.active => kPrimaryDark,
      BatchStatus.harvested => kWarning,
      BatchStatus.certified => kSuccess,
    };

String _anchorLabel(AnchorState state) => switch (state) {
      AnchorState.pending => 'Registro en blockchain pendiente',
      AnchorState.confirmed => 'Registrado en blockchain',
      AnchorState.failed => 'Falló el registro en blockchain',
    };

/// Batches of the farm: sowing, harvest and the certificate with its QR.
class TraceabilityPage extends StatefulWidget {
  const TraceabilityPage({super.key});

  @override
  State<TraceabilityPage> createState() => _TraceabilityPageState();
}

class _TraceabilityPageState extends State<TraceabilityPage> {
  List<Batch> _batches = [];
  List<Pond> _ponds = [];
  final Map<String, TraceCertificate> _certificates = {};
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final userId = context.read<AuthProvider>().user?.id ?? 0;
    try {
      final farm = await getOwnedFarm(userId);
      if (!mounted) return;
      if (farm == null) {
        setState(() {
          _loading = false;
          _loadError = 'No tienes una granja. Créala desde el Dashboard.';
        });
        return;
      }
      final ponds = await getPondsByFarm(farm.id);
      final batches = await getBatches();
      final certificates = await getCertificates();
      if (!mounted) return;
      setState(() {
        _ponds = ponds;
        _batches = batches;
        _certificates
          ..clear()
          ..addEntries(certificates.map((c) => MapEntry(c.publicCode, c)));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = apiErrorMessage(error,
            fallback: 'No se pudo cargar la trazabilidad. Intenta nuevamente.');
      });
    }
  }

  void _say(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _newBatch() async {
    final free = _ponds
        .where((pond) => !_batches.any(
            (b) => b.pondId == pond.id && b.status == BatchStatus.active))
        .toList();
    if (free.isEmpty) {
      _say('Todos tus estanques ya tienen un lote en crianza.');
      return;
    }
    final entry = await showDialog<(int, int, DateTime?)>(
      context: context,
      builder: (_) => _BatchDialog(ponds: free),
    );
    if (entry == null || !mounted) return;
    try {
      await createBatch(
          pondId: entry.$1, initialQuantity: entry.$2, sowingDate: entry.$3);
      if (mounted) await _load();
    } catch (error) {
      _say(apiErrorMessage(error, fallback: 'No se pudo registrar el lote.'));
    }
  }

  Future<void> _harvest(Batch batch) async {
    final entry = await showDialog<(double, int, double)>(
      context: context,
      builder: (_) => _HarvestDialog(batch: batch),
    );
    if (entry == null || !mounted) return;
    try {
      await registerHarvest(batch.id,
          biomassKg: entry.$1,
          accumulatedMortality: entry.$2,
          harvestTemperature: entry.$3);
      if (mounted) await _load();
    } catch (error) {
      _say(apiErrorMessage(error, fallback: 'No se pudo registrar la cosecha.'));
    }
  }

  Future<void> _issue(Batch batch) async {
    try {
      final certificate = await issueCertificate(batch.id);
      if (!mounted) return;
      await _load();
      if (mounted) await _showCertificate(certificate);
    } catch (error) {
      _say(apiErrorMessage(error,
          fallback: 'No se pudo emitir el certificado. Revisa que el lote '
              'esté cosechado.'));
    }
  }

  Future<void> _showCertificate(TraceCertificate certificate) async {
    final retry = await showDialog<bool>(
      context: context,
      builder: (_) => _CertificateDialog(certificate: certificate),
    );
    if (retry != true || !mounted) return;
    try {
      await retryAnchor(certificate.id);
      _say('El registro en blockchain se reintentará en unos segundos.');
      if (mounted) await _load();
    } catch (error) {
      _say(apiErrorMessage(error, fallback: 'No se pudo reintentar el registro.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DashboardLayout(
      currentRoute: '/trazabilidad',
      child: _loading
          ? const Center(child: CircularProgressIndicator(color: kPrimary))
          : _loadError != null
              ? RequestError(message: _loadError!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Trazabilidad',
                                      style: TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w800,
                                          color: kTextPrimary)),
                                  Text(
                                      'Lotes, cosechas y certificados con QR',
                                      style: TextStyle(
                                          color: kTextSecondary, fontSize: 14)),
                                ],
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: _newBatch,
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Nuevo lote'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        if (_batches.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(40),
                              child: Center(
                                child: Text(
                                    'Aún no registras lotes. Crea uno al '
                                    'sembrar un estanque.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: kTextSecondary, fontSize: 16)),
                              ),
                            ),
                          )
                        else
                          for (final batch in _batches) _batchCard(batch),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _batchCard(Batch batch) {
    final certificate = batch.certificatePublicCode == null
        ? null
        : _certificates[batch.certificatePublicCode];
    final details = <String>[
      'Siembra ${_day(batch.sowingDate)}',
      '${batch.initialQuantity} peces',
      if (batch.harvestedAt != null) 'Cosecha ${_day(batch.harvestedAt!)}',
      if (batch.biomassKg != null) '${batch.biomassKg} kg',
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(
                      '${batch.code} · ${batch.species} · ${batch.pondName}',
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: kTextPrimary)),
                ),
                const SizedBox(width: 10),
                Chip(
                  label: Text(_statusLabel(batch.status),
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _statusColor(batch.status))),
                  backgroundColor:
                      _statusColor(batch.status).withValues(alpha: 0.12),
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                ),
              ]),
              const SizedBox(height: 4),
              Text(details.join(' · '),
                  style:
                      const TextStyle(fontSize: 13, color: kTextSecondary)),
              if (certificate != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(_anchorLabel(certificate.anchorState),
                      style: TextStyle(
                          fontSize: 12,
                          color: certificate.anchorState == AnchorState.failed
                              ? kError
                              : kTextSecondary)),
                ),
            ]),
          ),
          const SizedBox(width: 12),
          (switch (batch.status) {
            BatchStatus.active => OutlinedButton.icon(
                onPressed: () => _harvest(batch),
                icon: const Icon(Icons.set_meal_outlined, size: 16),
                label: const Text('Registrar cosecha'),
              ),
            BatchStatus.harvested => ElevatedButton.icon(
                onPressed: () => _issue(batch),
                icon: const Icon(Icons.verified_outlined, size: 16),
                label: const Text('Emitir certificado'),
              ),
            BatchStatus.certified => OutlinedButton.icon(
                onPressed: certificate == null
                    ? null
                    : () => _showCertificate(certificate),
                icon: const Icon(Icons.qr_code_2, size: 16),
                label: const Text('Ver certificado'),
              ),
          }),
        ]),
      ),
    );
  }
}

class _BatchDialog extends StatefulWidget {
  final List<Pond> ponds;
  const _BatchDialog({required this.ponds});

  @override
  State<_BatchDialog> createState() => _BatchDialogState();
}

class _BatchDialogState extends State<_BatchDialog> {
  final _quantity = TextEditingController();
  late int _pondId = widget.ponds.first.id;
  DateTime? _sowingDate;
  String? _error;

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _sowingDate ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked != null) setState(() => _sowingDate = picked);
  }

  void _save() {
    final quantity = int.tryParse(_quantity.text.trim());
    if (quantity == null || quantity < 1) {
      setState(() => _error = 'Ingresa la cantidad de peces sembrados.');
      return;
    }
    Navigator.pop(context, (_pondId, quantity, _sowingDate));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuevo lote',
          style: TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(
            value: _pondId,
            decoration: const InputDecoration(
                labelText: 'Estanque', border: OutlineInputBorder()),
            items: [
              for (final pond in widget.ponds)
                DropdownMenuItem(value: pond.id, child: Text(pond.name)),
            ],
            onChanged: (value) => setState(() => _pondId = value ?? _pondId),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _quantity,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
                labelText: 'Peces sembrados', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event, size: 18),
              label: Text(_sowingDate == null
                  ? 'Fecha de siembra: hoy'
                  : 'Fecha de siembra: ${_day(_sowingDate!.toUtc().toIso8601String())}'),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: const TextStyle(fontSize: 12, color: kError)),
            ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        ElevatedButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}

class _HarvestDialog extends StatefulWidget {
  final Batch batch;
  const _HarvestDialog({required this.batch});

  @override
  State<_HarvestDialog> createState() => _HarvestDialogState();
}

class _HarvestDialogState extends State<_HarvestDialog> {
  final _biomass = TextEditingController();
  final _mortality = TextEditingController();
  final _temperature = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _biomass.dispose();
    _mortality.dispose();
    _temperature.dispose();
    super.dispose();
  }

  void _save() {
    final biomass = double.tryParse(_biomass.text.trim().replaceAll(',', '.'));
    final mortality = int.tryParse(_mortality.text.trim());
    final temperature =
        double.tryParse(_temperature.text.trim().replaceAll(',', '.'));
    if (biomass == null || biomass <= 0) {
      setState(() => _error = 'Ingresa la biomasa cosechada en kg.');
    } else if (mortality == null ||
        mortality < 0 ||
        mortality > widget.batch.initialQuantity) {
      setState(() => _error =
          'La mortalidad debe estar entre 0 y ${widget.batch.initialQuantity}.');
    } else if (temperature == null || temperature < 0 || temperature > 40) {
      setState(() => _error = 'La temperatura debe estar entre 0 y 40 °C.');
    } else {
      Navigator.pop(context, (biomass, mortality, temperature));
    }
  }

  Widget _field(TextEditingController controller, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Cosecha de ${widget.batch.code}',
          style: const TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _field(_biomass, 'Biomasa cosechada (kg)'),
          _field(_mortality, 'Mortalidad acumulada (peces)'),
          _field(_temperature, 'Temperatura al cosechar (°C)'),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('La cosecha se registra con la fecha de hoy.',
                style: TextStyle(fontSize: 12, color: kTextSecondary)),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: const TextStyle(fontSize: 12, color: kError)),
            ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        ElevatedButton(onPressed: _save, child: const Text('Registrar')),
      ],
    );
  }
}

class _CertificateDialog extends StatelessWidget {
  final TraceCertificate certificate;
  const _CertificateDialog({required this.certificate});

  @override
  Widget build(BuildContext context) {
    final url = verifyUrl(certificate.publicCode);
    return AlertDialog(
      title: const Text('Certificado de trazabilidad',
          style: TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: url, size: 220),
            ),
            const SizedBox(height: 12),
            SelectableText(url,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: kTextSecondary)),
            const SizedBox(height: 8),
            Text(_anchorLabel(certificate.anchorState),
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: switch (certificate.anchorState) {
                      AnchorState.confirmed => kSuccess,
                      AnchorState.failed => kError,
                      AnchorState.pending => kWarning,
                    })),
            if (certificate.anchorState == AnchorState.pending)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                    'El QR ya funciona. La prueba en blockchain tarda unos '
                    'segundos en confirmarse.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: kTextSecondary)),
              ),
          ]),
        ),
      ),
      actions: [
        if (certificate.anchorState == AnchorState.failed)
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reintentar registro')),
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: url)),
          child: const Text('Copiar enlace'),
        ),
        TextButton(
          onPressed: () {
            final router = GoRouter.of(context);
            Navigator.pop(context);
            router.go('/verify/${certificate.publicCode}');
          },
          child: const Text('Ver página pública'),
        ),
        ElevatedButton(
            onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      ],
    );
  }
}
