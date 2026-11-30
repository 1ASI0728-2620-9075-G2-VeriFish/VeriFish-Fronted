import 'server_time.dart';

/// Latest pH forecast of a pond, calculated by the Edge.
class PhForecast {
  final bool hasData;
  final String? measuredAt;
  final double? observedPh;
  final double? predictedPh;

  /// When the pH is expected to cross [limit]; null if no crossing is expected.
  final String? targetAt;
  final double? limit;

  /// `MIN` or `MAX`.
  final String? limitType;
  final bool preventive;
  final String? modelVersion;

  const PhForecast({
    required this.hasData,
    this.measuredAt,
    this.observedPh,
    this.predictedPh,
    this.targetAt,
    this.limit,
    this.limitType,
    this.preventive = false,
    this.modelVersion,
  });

  static const noData = PhForecast(hasData: false);

  factory PhForecast.fromJson(Map<String, dynamic> j) {
    if (j['status'] != 'OK') return noData;
    String? time(Object? value) =>
        value == null ? null : asUtcTimestamp(value.toString());
    return PhForecast(
      hasData: true,
      measuredAt: time(j['measuredAt']),
      observedPh: (j['observedPh'] as num?)?.toDouble(),
      predictedPh: (j['predictedPh'] as num?)?.toDouble(),
      targetAt: time(j['targetAt']),
      limit: (j['limit'] as num?)?.toDouble(),
      limitType: j['limitType']?.toString(),
      preventive: j['preventive'] == true,
      modelVersion: j['modelVersion']?.toString(),
    );
  }
}
