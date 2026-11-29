import 'package:flutter_test/flutter_test.dart';
import 'package:yaku_frontend/domain/notification.dart';
import 'package:yaku_frontend/domain/server_time.dart';
import 'package:yaku_frontend/domain/threshold.dart';

void main() {
  test('a critical alert is identified by its type and keeps its trigger data', () {
    final alert = AppNotification.fromJson({
      'id': 1,
      'type': 'CRITICAL',
      'message': 'Anomalies detected',
      'createdAt': '2026-11-26T15:00:00',
      'triggerValue': 8.6,
      'triggerSensorType': 'PH',
      'pondId': 4,
    });

    expect(alert.isCritical, isTrue);
    expect(alert.title, 'Alerta crítica: pH');
    expect(alert.triggerValue, 8.6);
    expect(alert.pondId, 4);
  });

  test('a warning without trigger data is not critical', () {
    final alert = AppNotification.fromJson({'id': 2, 'type': 'WARNING', 'message': 'x'});

    expect(alert.isCritical, isFalse);
    expect(alert.title, 'Advertencia');
  });

  test('server timestamps are read as UTC and zoned values are left unchanged', () {
    expect(asUtcTimestamp('2026-11-26T15:00:00'), '2026-11-26T15:00:00Z');
    expect(asUtcTimestamp('2026-11-26T15:00:00Z'), '2026-11-26T15:00:00Z');
    expect(asUtcTimestamp('2026-11-26T10:00:00-05:00'), '2026-11-26T10:00:00-05:00');
    expect(asUtcTimestamp(''), '');
  });

  test('thresholds keep the pH range and minimum ICA when saved again', () {
    final threshold = Threshold.fromJson({
      'id': 1,
      'species': 'TRUCHA',
      'minTemperature': 10,
      'maxTemperature': 18,
      'minTurbidity': 3.5,
      'maxTurbidity': 4.5,
      'minPh': 6.5,
      'maxPh': 8,
      'ica': 40,
    });

    expect(threshold.toJson(), containsPair('minPh', 6.5));
    expect(threshold.toJson(), containsPair('maxPh', 8.0));
    expect(threshold.toJson(), containsPair('ica', 40.0));
  });
}
