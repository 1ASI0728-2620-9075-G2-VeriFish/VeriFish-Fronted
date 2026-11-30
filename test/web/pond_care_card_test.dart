import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaku_frontend/domain/notification.dart';
import 'package:yaku_frontend/infrastructure/http_client.dart';
import 'package:yaku_frontend/presentation/widgets/pond_care_card.dart';

class CareStub implements HttpClientAdapter {
  final records = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body,
      Future<void>? cancelFuture) async {
    final now = DateTime.now().toUtc();
    dynamic data;
    var status = 200;
    if (options.path.endsWith('/forecast')) {
      data = {
        'status': 'OK',
        'measuredAt':
            now.subtract(const Duration(minutes: 1)).toIso8601String(),
        'observedPh': 7.6,
        'predictedPh': 8.0,
        'targetAt': now.add(const Duration(minutes: 3)).toIso8601String(),
        'limit': 8.0,
        'limitType': 'MAX',
        'preventive': true,
        'modelVersion': 'ph-lr-1',
      };
    } else if (options.method == 'POST') {
      final sent = Map<String, dynamic>.from(options.data as Map);
      final record = <String, dynamic>{
        'id': 1,
        'pondId': 4,
        'userId': 7,
        ...sent,
      };
      records.add(record);
      data = record;
      status = 201;
    } else {
      data = records;
    }
    return ResponseBody.fromString(jsonEncode(data), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('preventive warnings are told apart from threshold alerts', () {
    final notification = AppNotification.fromJson({
      'id': 1,
      'type': 'WARNING',
      'message': 'Aviso',
      'createdAt': '2026-11-30T12:00:00',
      'triggerSensorType': 'PH',
      'category': 'PREVENTIVE_PH',
    });

    expect(notification.title, 'Aviso preventivo de pH');
  });

  testWidgets('shows the next review and restarts after a maintenance',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final stub = CareStub();
    final original = httpClient.httpClientAdapter;
    httpClient.httpClientAdapter = stub;
    addTearDown(() => httpClient.httpClientAdapter = original);

    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(child: PondCareCard(pondId: 4)))));
    await tester.pumpAndSettle();

    expect(find.textContaining('Revisar antes de las'), findsOneWidget);
    expect(find.text('Sin mantenimientos registrados.'), findsOneWidget);

    await tester.tap(find.text('Registrar mantenimiento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(stub.records.single['type'], 'WATER_CHANGE');
    expect(find.text('Esperando un nuevo pronóstico'), findsOneWidget);
    expect(find.textContaining('Cambio de agua'), findsOneWidget);
  });
}
