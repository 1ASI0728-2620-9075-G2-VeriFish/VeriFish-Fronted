import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaku_frontend/domain/equipment_command.dart';
import 'package:yaku_frontend/domain/forecast.dart';
import 'package:yaku_frontend/domain/maintenance.dart';
import 'package:yaku_frontend/domain/notification.dart';
import 'package:yaku_frontend/infrastructure/forecast_service.dart';
import 'package:yaku_frontend/infrastructure/http_client.dart';
import 'package:yaku_frontend/utils/token_storage.dart';

class UnauthorizedStub implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body,
          Future<void>? cancelFuture) async =>
      ResponseBody.fromString('', 401);

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reads a forecast and the absence of data', () {
    final forecast = PhForecast.fromJson({
      'status': 'OK',
      'observedPh': 6.9,
      'predictedPh': 6.5,
      'targetAt': null,
      'preventive': true,
    });
    expect(forecast.hasData, isTrue);
    expect(forecast.predictedPh, 6.5);
    expect(forecast.targetAt, isNull);
    expect(PhForecast.fromJson({'status': 'NO_DATA'}).hasData, isFalse);
  });

  test('reads maintenance records, commands and notification categories', () {
    final record = MaintenanceRecord.fromJson(
        {'id': 1, 'pondId': 2, 'userId': 3, 'type': 'WATER_CHANGE'});
    expect(record.type, MaintenanceType.waterChange);

    final command = EquipmentCommand.fromJson(
        {'commandId': 'c-101', 'status': 'EXECUTED'});
    expect(command.status, CommandStatus.executed);

    final notification = AppNotification.fromJson(
        {'id': 1, 'type': 'WARNING', 'category': 'PREVENTIVE_PH'});
    expect(notification.isPreventive, isTrue);
    expect(AppNotification.fromJson({'id': 2}).category, 'THRESHOLD');
  });

  test('an unavailable endpoint gives no data and keeps the session', () async {
    SharedPreferences.setMockInitialValues({'yaku_access_token': 'token'});
    final original = httpClient.httpClientAdapter;
    httpClient.httpClientAdapter = UnauthorizedStub();
    addTearDown(() => httpClient.httpClientAdapter = original);

    expect((await getPhForecast(1)).hasData, isFalse);
    expect(await TokenStorage.getToken(), 'token');
  });
}
