import 'server_time.dart';

class AppNotification {
  final int id;
  final String type;
  final String message;
  final String createdAt;
  final double? triggerValue;
  final String? triggerSensorType;
  final int? pondId;

  /// `THRESHOLD` (a limit was crossed) or `PREVENTIVE_PH` (a forecast).
  final String category;

  const AppNotification({required this.id, required this.type, required this.message, required this.createdAt, this.triggerValue, this.triggerSensorType, this.pondId, this.category = 'THRESHOLD'});

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
    id: j['id'] as int,
    type: j['type']?.toString() ?? '',
    message: j['message']?.toString() ?? '',
    createdAt: asUtcTimestamp(j['createdAt']?.toString() ?? ''),
    triggerValue: (j['triggerValue'] as num?)?.toDouble(),
    triggerSensorType: j['triggerSensorType']?.toString(),
    pondId: (j['pondId'] as num?)?.toInt(),
    category: j['category']?.toString() ?? 'THRESHOLD',
  );

  String get relativeTime {
    try {
      final diff = DateTime.now().difference(DateTime.parse(createdAt));
      if (diff.inMinutes < 1) return 'Ahora';
      if (diff.inMinutes < 60) return 'Hace ${diff.inMinutes} min';
      if (diff.inHours < 24) return 'Hace ${diff.inHours}h';
      return 'Hace ${diff.inDays}d';
    } catch (_) { return ''; }
  }

  bool get isCritical => type.toUpperCase() == 'CRITICAL';

  bool get isPreventive => category == 'PREVENTIVE_PH';

  /// Name of the parameter that triggered the alert, when the alert has one.
  String? get sensorLabel => switch (triggerSensorType) {
    'TEMPERATURE' => 'Temperatura',
    'TURBIDITY' => 'Turbidez',
    'PH' => 'pH',
    'ICA' => 'ICA',
    _ => null,
  };

  String get title {
    if (isPreventive) return 'Aviso preventivo de pH';
    final severity = switch (type.toUpperCase()) {
      'CRITICAL' => 'Alerta crítica',
      'WARNING' => 'Advertencia',
      _ => type,
    };
    final sensor = sensorLabel;
    return sensor == null ? severity : '$severity: $sensor';
  }
}
