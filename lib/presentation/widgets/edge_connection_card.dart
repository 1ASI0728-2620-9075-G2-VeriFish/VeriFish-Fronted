import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/api_config.dart';
import '../../config/theme.dart';
import '../../domain/edge_connection.dart';
import '../../infrastructure/api_error.dart';
import '../../infrastructure/edge_service.dart';

/// Shows the administrator how to connect the farm Edge and when it last reported.
class EdgeConnectionCard extends StatefulWidget {
  final int userId;
  const EdgeConnectionCard({super.key, required this.userId});

  @override
  State<EdgeConnectionCard> createState() => _EdgeConnectionCardState();
}

class _EdgeConnectionCardState extends State<EdgeConnectionCard> {
  EdgeCredentials? _credentials;
  EdgeStatus? _status;
  String? _error;
  bool _loading = true;
  bool _showKey = false;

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
      final credentials = await getEdgeCredentials(widget.userId);
      final status = credentials == null ? null : await getEdgeStatus(credentials.farmId);
      if (!mounted) return;
      setState(() {
        _credentials = credentials;
        _status = status;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(error, fallback: 'No se pudo consultar la conexión del Edge.');
        _loading = false;
      });
    }
  }

  Future<void> _copy(String value, String what) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: value));
    messenger.showSnackBar(SnackBar(content: Text('$what copiado')));
  }

  String _lastSeen(DateTime? time) {
    if (time == null) return 'Aún no se ha conectado';
    final local = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'Último contacto: ${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text('Conectar Edge',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kTextPrimary)),
            ),
            IconButton(
              tooltip: 'Actualizar',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh, size: 18),
            ),
          ]),
          const SizedBox(height: 8),
          ..._content(),
        ]),
      ),
    );
  }

  List<Widget> _content() {
    if (_loading) {
      return const [Center(child: CircularProgressIndicator(color: kPrimary))];
    }
    if (_error != null) {
      return [Text(_error!, style: const TextStyle(color: kError, fontSize: 13))];
    }
    final credentials = _credentials;
    if (credentials == null) {
      return const [
        Text('Primero registra tu granja.', style: TextStyle(color: kTextSecondary, fontSize: 13)),
      ];
    }
    final connected = _status?.connected ?? false;
    final server = EdgeCredentials.serverUrl(apiBaseUrl);
    return [
      Row(children: [
        Icon(connected ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
            color: connected ? kSuccess : kTextSecondary, size: 20),
        const SizedBox(width: 8),
        Text(connected ? 'Conectado' : 'Sin conexión',
            style: TextStyle(fontWeight: FontWeight.w700, color: connected ? kSuccess : kTextSecondary)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(_lastSeen(_status?.lastSeenAt),
              style: const TextStyle(fontSize: 12, color: kTextSecondary)),
        ),
      ]),
      const SizedBox(height: 12),
      _field('ID de granja', '${credentials.farmId}', '${credentials.farmId}'),
      _field('Dirección del servidor', server, server),
      _field(
        'Clave de la granja',
        _showKey ? credentials.farmKey : '••••••••••••••••',
        credentials.farmKey,
        extra: IconButton(
          tooltip: _showKey ? 'Ocultar clave' : 'Mostrar clave',
          onPressed: () => setState(() => _showKey = !_showKey),
          icon: Icon(_showKey ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: () => _copy(credentials.pairingCode, 'Código de vinculación'),
        icon: const Icon(Icons.link, size: 18),
        label: const Text('Copiar código de vinculación'),
      ),
      const SizedBox(height: 4),
      const Text('Pégalo en el panel del Edge (puerto 5001) y pulsa Vincular.',
          style: TextStyle(fontSize: 11, color: kTextSecondary)),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => _copy(credentials.toEnvFile(apiBaseUrl), 'Archivo .env'),
        icon: const Icon(Icons.copy_all_outlined, size: 18),
        label: const Text('Copiar configuración .env'),
      ),
      const SizedBox(height: 8),
      const Text('La clave permite enviar datos de tu granja. No la compartas.',
          style: TextStyle(fontSize: 11, color: kTextSecondary)),
    ];
  }

  Widget _field(String label, String shown, String value, {Widget? extra}) {
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 11, color: kTextSecondary)),
          Text(shown, style: const TextStyle(fontSize: 13, color: kTextPrimary)),
          const SizedBox(height: 8),
        ]),
      ),
      if (extra != null) extra,
      IconButton(
        tooltip: 'Copiar $label',
        onPressed: () => _copy(value, label),
        icon: const Icon(Icons.copy_outlined, size: 18),
      ),
    ]);
  }
}
