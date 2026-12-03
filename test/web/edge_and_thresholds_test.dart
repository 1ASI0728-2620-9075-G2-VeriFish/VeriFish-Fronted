import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaku_frontend/domain/edge_connection.dart';
import 'package:yaku_frontend/infrastructure/http_client.dart';
import 'package:yaku_frontend/presentation/widgets/edge_connection_card.dart';

class EdgeStub implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body,
      Future<void>? cancelFuture) async {
    final dynamic data = options.path.endsWith('/edge-status')
        ? {'connected': true, 'lastSeenAt': '2026-11-30T12:00:00Z'}
        : [
            {'id': 3, 'ownerId': 7, 'farmToken': 'test-farm-key'}
          ];
    return ResponseBody.fromString(jsonEncode(data), 200,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('the Edge file points to the server without the web API suffix', () {
    const credentials = EdgeCredentials(farmId: 3, farmKey: 'test-farm-key');

    final file = credentials.toEnvFile('https://example.test/api');

    expect(file, contains('API_BASE_URL=https://example.test\n'));
    expect(file, contains('API_URL=https://example.test/api/v1/telemetry/manual-ingest\n'));
    expect(file, contains('FARM_ID=3\n'));
  });

  test('the pairing code joins the farm id and the key in one value', () {
    const credentials = EdgeCredentials(farmId: 15, farmKey: 'test-farm-key');

    expect(credentials.pairingCode, '15:test-farm-key');
  });

  testWidgets('the farm key stays hidden until the administrator shows it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final original = httpClient.httpClientAdapter;
    httpClient.httpClientAdapter = EdgeStub();
    addTearDown(() => httpClient.httpClientAdapter = original);

    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: EdgeConnectionCard(userId: 7)))));
    await tester.pumpAndSettle();

    expect(find.text('Conectado'), findsOneWidget);
    expect(find.text('test-farm-key'), findsNothing);

    await tester.tap(find.byTooltip('Mostrar clave'));
    await tester.pump();

    expect(find.text('test-farm-key'), findsOneWidget);
  });
}
