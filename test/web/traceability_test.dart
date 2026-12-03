import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaku_frontend/config/public_urls.dart';
import 'package:yaku_frontend/domain/traceability.dart';
import 'package:yaku_frontend/infrastructure/http_client.dart';
import 'package:yaku_frontend/presentation/pages/public/verify_page.dart';

Map<String, dynamic> _verification(String status, {String? txHash}) => {
      'status': status,
      'integrityOk': status != 'ALTERED',
      'issuedAt': '2026-12-03T03:59:06Z',
      'contentHash': 'c50f9717cf2c984f46272ec4c444f5916a0a7e799c588526e04fd66a9beeaa56',
      'anchor': {
        'status': txHash == null ? 'PENDING' : 'CONFIRMED',
        'network': txHash == null ? null : 'polygon-amoy',
        'txHash': txHash,
        'blockNumber': txHash == null ? null : 54447562,
        'contractAddress': txHash == null
            ? null
            : '0x6C6F1Ed564F386BB4089d26E7b7bf3443428153f',
        'explorerUrl':
            txHash == null ? null : 'https://amoy.polygonscan.com/tx/$txHash',
      },
      'content': {
        'version': 1,
        'issuedAt': '2026-12-03T03:59:06Z',
        'batch': {
          'code': 'LOT-1',
          'species': 'TRUCHA',
          'pond': 'Wa',
          'sowingDate': '2026-11-29T00:00:00Z',
          'harvestDate': '2026-12-03T03:58:43Z',
          'initialQuantity': 500,
          'biomassKg': 120.0,
          'accumulatedMortality': 10,
          'harvestTemperature': 12.5,
        },
        'farm': {'name': 'Andres Farm'},
        'waterQuality': {
          'coveragePercent': 12.5,
          'readings': 40,
          'sensors': {
            'PH': {'average': 7.2, 'minimum': 6.9, 'maximum': 7.6, 'samples': 20},
          },
        },
      },
    };

class VerifyStub implements HttpClientAdapter {
  final Map<String, dynamic>? body;
  final int status;
  VerifyStub(this.body, {this.status = 200});

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? data,
      Future<void>? cancelFuture) async {
    return ResponseBody.fromString(jsonEncode(body ?? {}), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _open(WidgetTester tester, VerifyStub stub) async {
  SharedPreferences.setMockInitialValues({});
  final original = httpClient.httpClientAdapter;
  httpClient.httpClientAdapter = stub;
  addTearDown(() => httpClient.httpClientAdapter = original);
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: VerifyPage(publicCode: 'abc')));
  await tester.pumpAndSettle();
}

void main() {
  test('the QR points to the public verification page', () {
    expect(verifyUrl('AbC_123'), endsWith('/#/verify/AbC_123'));
  });

  test('an unknown verification status is never shown as verified', () {
    expect(VerificationStatus.fromApi('SOMETHING_NEW'),
        VerificationStatus.chainUnavailable);
    expect(VerificationStatus.fromApi('VERIFIED'), VerificationStatus.verified);
  });

  test('a batch and its certificate are read from the API', () {
    final batch = Batch.fromJson({
      'id': 3,
      'pondId': 19,
      'pondName': 'Wa',
      'species': 'TRUCHA',
      'status': 'HARVESTED',
      'sowingDate': '2026-11-29T00:00:00',
      'initialQuantity': 500,
      'biomassKg': 120,
    });
    expect(batch.code, 'LOT-3');
    expect(batch.status, BatchStatus.harvested);
    expect(batch.sowingDate, endsWith('Z'));
    expect(batch.biomassKg, 120.0);

    final certificate = TraceCertificate.fromJson({
      'id': 1,
      'batchId': 3,
      'publicCode': 'abc',
      'contentHash': 'h',
      'issuedAt': '2026-12-03T03:59:06Z',
      'anchorStatus': 'FAILED',
    });
    expect(certificate.anchorState, AnchorState.failed);
    expect(certificate.txHash, isNull);
  });

  testWidgets('a verified certificate shows its data and the proof',
      (tester) async {
    await _open(tester, VerifyStub(_verification('VERIFIED', txHash: '0xabc123')));

    expect(find.text('Registro verificable e inalterado'), findsOneWidget);
    expect(find.text('LOT-1'), findsOneWidget);
    expect(find.text('Andres Farm'), findsOneWidget);
    expect(find.text('TRUCHA'), findsOneWidget);
    expect(find.text('polygon-amoy'), findsOneWidget);
    expect(find.text('Ver transacción'), findsOneWidget);
    expect(find.text('Copiar huella'), findsOneWidget);
  });

  testWidgets('a pending certificate does not claim a verification',
      (tester) async {
    await _open(tester, VerifyStub(_verification('PENDING_ANCHOR')));

    expect(find.textContaining('registro en blockchain pendiente'), findsOneWidget);
    expect(find.text('Registro verificable e inalterado'), findsNothing);
    expect(find.text('Ver transacción'), findsNothing);
  });

  testWidgets('an altered certificate is shown as not valid', (tester) async {
    await _open(tester, VerifyStub(_verification('ALTERED')));

    expect(find.text('El contenido no coincide con su huella'), findsOneWidget);
    expect(find.text('Registro verificable e inalterado'), findsNothing);
  });

  testWidgets('an unknown code explains that it was not found', (tester) async {
    await _open(tester, VerifyStub({'message': 'Certificate not found'}, status: 404));

    expect(find.textContaining('No existe un certificado'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
