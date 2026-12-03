import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../config/theme.dart';
import '../../../domain/traceability.dart';
import '../../../infrastructure/api_error.dart';
import '../../../infrastructure/traceability_service.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _dayAndClock(String utc) {
  final time = DateTime.tryParse(utc)?.toLocal();
  if (time == null) return '--';
  return '${_two(time.day)}/${_two(time.month)}/${time.year} '
      '${_two(time.hour)}:${_two(time.minute)}';
}

String _day(String utc) {
  final time = DateTime.tryParse(utc)?.toLocal();
  if (time == null) return '--';
  return '${_two(time.day)}/${_two(time.month)}/${time.year}';
}

String _number(Object? value, {int decimals = 2}) {
  if (value is num) {
    return value == value.roundToDouble() && decimals > 0
        ? value.toInt().toString()
        : value.toStringAsFixed(decimals);
  }
  return '--';
}

const _sensorNames = {
  'TEMPERATURE': 'Temperatura (°C)',
  'PH': 'pH',
  'TURBIDITY': 'Turbidez (NTU)',
  'ICA': 'ICA',
};

class _Banner {
  final IconData icon;
  final Color color;
  final String title;
  final String detail;
  const _Banner(this.icon, this.color, this.title, this.detail);
}

_Banner _bannerOf(VerificationStatus status) => switch (status) {
      VerificationStatus.verified => const _Banner(
          Icons.verified_outlined,
          kSuccess,
          'Registro verificable e inalterado',
          'El contenido de este certificado coincide con la huella registrada '
              'en la blockchain. No fue modificado después de emitirse.'),
      VerificationStatus.pendingAnchor => const _Banner(
          Icons.hourglass_top,
          kWarning,
          'Certificado emitido, registro en blockchain pendiente',
          'El contenido está íntegro, pero su huella todavía no se confirma en '
              'la blockchain. Vuelve a consultar en unos minutos.'),
      VerificationStatus.altered => const _Banner(
          Icons.error_outline,
          kError,
          'El contenido no coincide con su huella',
          'Este certificado fue modificado o está dañado. No lo consideres '
              'válido y pide una aclaración al productor.'),
      VerificationStatus.notOnChain => const _Banner(
          Icons.error_outline,
          kError,
          'Huella no encontrada en la blockchain',
          'No se pudo comprobar este certificado. Pide una aclaración al '
              'productor.'),
      VerificationStatus.chainUnavailable => const _Banner(
          Icons.cloud_off_outlined,
          kTextSecondary,
          'No se pudo consultar la blockchain',
          'No se puede afirmar nada por ahora. Intenta de nuevo en unos '
              'minutos.'),
    };

/// Public page opened by the QR of a certificate. It needs no session.
class VerifyPage extends StatefulWidget {
  final String publicCode;
  const VerifyPage({super.key, required this.publicCode});

  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends State<VerifyPage> {
  VerificationResult? _result;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await verifyCertificate(widget.publicCode);
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is DioException && error.response?.statusCode == 404
            ? 'No existe un certificado con este código. Revisa que el QR '
                'esté completo.'
            : apiErrorMessage(error,
                fallback: 'No se pudo verificar el certificado.');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: kPrimary))
                : _error != null
                    ? _failure()
                    : _content(_result!),
          ),
        ),
      ),
    );
  }

  Widget _failure() => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.search_off, size: 44, color: kTextSecondary),
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: _load, child: const Text('Reintentar')),
        ]),
      );

  Widget _content(VerificationResult result) {
    final banner = _bannerOf(result.status);
    return ListView(padding: const EdgeInsets.all(20), children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text('YakuTrace · Verificación de certificado',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: kTextSecondary)),
      ),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: banner.color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: banner.color.withValues(alpha: 0.5)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(banner.icon, color: banner.color, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(banner.title,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: banner.color)),
              const SizedBox(height: 6),
              Text(banner.detail,
                  style: const TextStyle(fontSize: 13, color: kTextPrimary)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      _batchCard(result),
      const SizedBox(height: 16),
      _qualityCard(result),
      const SizedBox(height: 16),
      _proofCard(result),
      const SizedBox(height: 16),
      const Text(
        'Este certificado indica que las condiciones medidas del agua se '
        'registraron y no se alteraron después de emitirse. No garantiza por '
        'sí solo el cuidado de los peces ni la calidad del producto: '
        'contrasta el QR con la mercancía y sus documentos.',
        style: TextStyle(fontSize: 12, color: kTextSecondary),
      ),
    ]);
  }

  Widget _card(String title, List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: kSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.bold, color: kNavy)),
          const SizedBox(height: 10),
          ...children,
        ]),
      );

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 170,
            child: Text(label,
                style: const TextStyle(fontSize: 13, color: kTextSecondary)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontSize: 13, color: kTextPrimary)),
          ),
        ]),
      );

  Widget _batchCard(VerificationResult result) {
    final batch = result.batch;
    return _card('Lote', [
      _row('Código', batch['code']?.toString() ?? '--'),
      _row('Productor', result.farm['name']?.toString() ?? '--'),
      _row('Especie', batch['species']?.toString() ?? '--'),
      _row('Estanque', batch['pond']?.toString() ?? '--'),
      _row('Siembra', _day(batch['sowingDate']?.toString() ?? '')),
      _row('Cosecha', _day(batch['harvestDate']?.toString() ?? '')),
      _row('Cantidad inicial', _number(batch['initialQuantity'], decimals: 0)),
      _row('Biomasa cosechada', '${_number(batch['biomassKg'])} kg'),
      _row('Mortalidad acumulada',
          _number(batch['accumulatedMortality'], decimals: 0)),
      _row('Temperatura al cosechar', '${_number(batch['harvestTemperature'])} °C'),
      _row('Emitido', _dayAndClock(result.issuedAt)),
    ]);
  }

  Widget _qualityCard(VerificationResult result) {
    final quality = result.waterQuality;
    final sensors = quality['sensors'] is Map
        ? Map<String, dynamic>.from(quality['sensors'] as Map)
        : <String, dynamic>{};
    return _card('Calidad del agua durante el ciclo', [
      _row('Lecturas registradas', _number(quality['readings'], decimals: 0)),
      _row('Cobertura de datos', '${_number(quality['coveragePercent'], decimals: 1)} %'),
      const SizedBox(height: 6),
      if (sensors.isEmpty)
        const Text('No hay lecturas en el periodo del lote.',
            style: TextStyle(fontSize: 13, color: kTextSecondary))
      else
        Table(
          columnWidths: const {0: FlexColumnWidth(2)},
          children: [
            const TableRow(children: [
              Text('Variable',
                  style: TextStyle(fontSize: 12, color: kTextSecondary)),
              Text('Promedio',
                  style: TextStyle(fontSize: 12, color: kTextSecondary)),
              Text('Mínimo',
                  style: TextStyle(fontSize: 12, color: kTextSecondary)),
              Text('Máximo',
                  style: TextStyle(fontSize: 12, color: kTextSecondary)),
            ]),
            for (final entry in sensors.entries)
              TableRow(children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_sensorNames[entry.key] ?? entry.key,
                      style: const TextStyle(fontSize: 13)),
                ),
                for (final key in const ['average', 'minimum', 'maximum'])
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                        _number((entry.value as Map)[key]),
                        style: const TextStyle(fontSize: 13)),
                  ),
              ]),
          ],
        ),
    ]);
  }

  Widget _proofCard(VerificationResult result) {
    final explorer = result.explorerUrl;
    return _card('Prueba en blockchain', [
      _row('Red', result.network ?? 'Pendiente'),
      if (result.contractAddress != null)
        _row('Contrato', result.contractAddress!),
      if (result.blockNumber != null)
        _row('Bloque', result.blockNumber.toString()),
      _row('Huella (SHA-256)', result.contentHash),
      const SizedBox(height: 4),
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(
          onPressed: () => Clipboard.setData(ClipboardData(text: result.contentHash)),
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copiar huella'),
        ),
        if (explorer != null && explorer.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () =>
                launchUrl(Uri.parse(explorer), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Ver transacción'),
          ),
      ]),
    ]);
  }
}
