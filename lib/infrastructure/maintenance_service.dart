import '../config/api_config.dart';
import '../domain/maintenance.dart';
import 'http_client.dart';
import 'pending_endpoint.dart';

/// Maintenance records of a pond, newest first.
Future<List<MaintenanceRecord>> getMaintenance(int pondId) async {
  final list =
      await getIfAvailable<List<dynamic>>(ApiEndpoints.pondMaintenance(pondId));
  return (list ?? [])
      .map((e) => MaintenanceRecord.fromJson(e as Map<String, dynamic>))
      .toList();
}

Future<MaintenanceRecord> recordMaintenance(
  int pondId, {
  required MaintenanceType type,
  String notes = '',
  DateTime? performedAt,
}) async {
  final res = await httpClient.post(
    ApiEndpoints.pondMaintenance(pondId),
    data: {
      'type': type.apiValue,
      'notes': notes,
      'performedAt': (performedAt ?? DateTime.now()).toUtc().toIso8601String(),
    },
  );
  return MaintenanceRecord.fromJson(res.data as Map<String, dynamic>);
}
