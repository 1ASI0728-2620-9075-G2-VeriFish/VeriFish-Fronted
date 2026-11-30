import 'server_time.dart';

enum MaintenanceType {
  waterChange('WATER_CHANGE'),
  filterCleaning('FILTER_CLEANING'),
  other('OTHER');

  final String apiValue;
  const MaintenanceType(this.apiValue);

  static MaintenanceType fromApi(String? value) => values.firstWhere(
      (type) => type.apiValue == value,
      orElse: () => MaintenanceType.other);
}

/// A care task done on a pond.
class MaintenanceRecord {
  final int id;
  final int pondId;
  final int userId;
  final MaintenanceType type;
  final String notes;

  /// UTC timestamp.
  final String performedAt;

  const MaintenanceRecord({
    required this.id,
    required this.pondId,
    required this.userId,
    required this.type,
    required this.notes,
    required this.performedAt,
  });

  factory MaintenanceRecord.fromJson(Map<String, dynamic> j) =>
      MaintenanceRecord(
        id: (j['id'] as num).toInt(),
        pondId: (j['pondId'] as num?)?.toInt() ?? 0,
        userId: (j['userId'] as num?)?.toInt() ?? 0,
        type: MaintenanceType.fromApi(j['type']?.toString()),
        notes: j['notes']?.toString() ?? '',
        performedAt: asUtcTimestamp(j['performedAt']?.toString() ?? ''),
      );
}
