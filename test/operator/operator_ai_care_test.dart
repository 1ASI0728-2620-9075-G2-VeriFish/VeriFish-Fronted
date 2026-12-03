import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaku_frontend/domain/user.dart';
import 'package:yaku_frontend/infrastructure/auth_provider.dart';
import 'package:yaku_frontend/infrastructure/fcm_service.dart';
import 'package:yaku_frontend/infrastructure/http_client.dart';
import 'package:yaku_frontend/l10n/app_localizations.dart';
import 'package:yaku_frontend/presentation/pages/operator/operator_alerts_page.dart';
import 'package:yaku_frontend/presentation/pages/operator/operator_home_page.dart';
import 'package:yaku_frontend/presentation/pages/operator/operator_pond_detail_page.dart';

class _OperatorAuth extends AuthProvider {
  @override
  User get user => const User(
        id: 12,
        username: 'operario',
        firstName: 'Carlos',
        lastName: 'Lopez',
        email: 'carlos@example.com',
        role: 'OPERATOR',
      );
}

class _AiCareApiStub implements HttpClientAdapter {
  Map<String, dynamic> forecastResponse = {'status': 'NO_DATA'};
  List<Map<String, dynamic>> maintenanceRecords = [];
  List<Map<String, dynamic>> notifications = [];
  final List<Map<String, dynamic>> postedMaintenances = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancelFuture,
  ) async {
    var status = 200;
    dynamic data = [];

    if (options.path == '/v1/farms/me') {
      data = {'id': 1, 'ownerId': 7, 'name': 'Granja Andina'};
    } else if (options.path.startsWith('/v1/ponds/operator/')) {
      data = [
        {
          'id': 5,
          'farmId': 1,
          'name': 'Estanque Norte',
          'species': 'TRUCHA',
          'volume': 1200,
          'status': 'ACTIVE',
          'assignedOperatorId': 12,
        },
      ];
    } else if (options.path == '/v1/ponds/5') {
      data = {
        'id': 5,
        'farmId': 1,
        'name': 'Estanque Norte',
        'species': 'TRUCHA',
        'volume': 1200,
        'status': 'ACTIVE',
        'assignedOperatorId': 12,
      };
    } else if (options.path == '/v1/telemetry/ponds/5/status') {
      data = [
        {
          'sensorType': 'PH',
          'measurement': {'value': 7.5, 'unit': ''},
          'timestamp': DateTime.now().toUtc().toIso8601String(),
        },
      ];
    } else if (options.path == '/v1/telemetry/ponds/5/historical') {
      data = [];
    } else if (options.path.startsWith('/v1/telemetry/thresholds/')) {
      data = {
        'id': 1,
        'species': 'TRUCHA',
        'minTemperature': 18.0,
        'maxTemperature': 26.0,
        'minTurbidity': 0.0,
        'maxTurbidity': 5.0,
        'minPh': 6.5,
        'maxPh': 8.0,
        'ica': 50.0,
      };
    } else if (options.path == '/v1/ponds/5/forecast') {
      data = forecastResponse;
    } else if (options.path == '/v1/ponds/5/maintenance' &&
        options.method == 'POST') {
      final sent = Map<String, dynamic>.from(options.data as Map);
      postedMaintenances.add(sent);
      final record = <String, dynamic>{
        'id': maintenanceRecords.length + 1,
        'pondId': 5,
        'userId': 12,
        ...sent,
      };
      maintenanceRecords = [record, ...maintenanceRecords];
      data = record;
      status = 201;
    } else if (options.path == '/v1/ponds/5/maintenance') {
      data = maintenanceRecords;
    } else if (options.path == '/v1/users/12/notifications') {
      data = notifications;
    } else if (options.path == '/v1/equipment') {
      data = [];
    }

    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _AiCareApiStub api;
  late HttpClientAdapter originalAdapter;
  late _OperatorAuth auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FcmService.resetForTesting();
    originalAdapter = httpClient.httpClientAdapter;
    api = _AiCareApiStub();
    httpClient.httpClientAdapter = api;
    auth = _OperatorAuth();
  });

  tearDown(() async {
    await FcmService.resetForTesting();
    auth.dispose();
    httpClient.httpClientAdapter = originalAdapter;
  });

  Future<GoRouter> openRouter(
    WidgetTester tester, {
    required String initialLocation,
  }) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(path: '/op/home', builder: (_, _) => const OperatorHomePage()),
        GoRoute(
          path: '/op/pond/:id',
          builder: (_, state) => OperatorPondDetailPage(
            pondId: int.parse(state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/op/alerts',
          builder: (_, _) => const OperatorAlertsPage(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp.router(
          locale: const Locale('es', '419'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  group('M6 - Estimated next check (pH forecast)', () {
    testWidgets('handles NO_DATA gracefully', (tester) async {
      api.forecastResponse = {'status': 'NO_DATA'};
      await openRouter(tester, initialLocation: '/op/pond/5');

      await tester.scrollUntilVisible(
        find.text('Próxima revisión estimada'),
        300,
      );
      expect(find.text('Todavía no hay pronóstico'), findsOneWidget);
      expect(find.byIcon(Icons.hourglass_empty_rounded), findsOneWidget);
    });

    testWidgets('handles safe forecast with no expected crossing', (
      tester,
    ) async {
      final now = DateTime.now().toUtc();
      api.forecastResponse = {
        'status': 'OK',
        'measuredAt':
            now.subtract(const Duration(minutes: 1)).toIso8601String(),
        'observedPh': 7.20,
        'predictedPh': 7.25,
        'targetAt': null,
        'limit': null,
        'limitType': null,
        'preventive': false,
        'modelVersion': 'ph-lr-1',
      };

      await openRouter(tester, initialLocation: '/op/pond/5');
      await tester.scrollUntilVisible(
        find.text('Sin cruce de pH previsto'),
        300,
      );

      expect(find.text('Sin cruce de pH previsto'), findsOneWidget);
      expect(find.textContaining('pH actual 7.20'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    });
  });

  group('M7 - Preventive warning vs critical alert (text and icon)', () {
    testWidgets('distinguishes preventive and critical alerts by text and icon',
        (tester) async {
      final now = DateTime.now().toUtc().toIso8601String();
      api.notifications = [
        {
          'id': 1,
          'type': 'WARNING',
          'message': 'El pH tiende a subir cerca del límite máximo',
          'createdAt': now,
          'triggerSensorType': 'PH',
          'pondId': 5,
          'category': 'PREVENTIVE_PH',
        },
        {
          'id': 2,
          'type': 'CRITICAL',
          'message': 'pH fuera del rango seguro (8.6)',
          'createdAt': now,
          'triggerSensorType': 'PH',
          'triggerValue': 8.6,
          'pondId': 5,
          'category': 'THRESHOLD',
        },
      ];

      await openRouter(tester, initialLocation: '/op/alerts');

      // Preventive has its own icon, badge text and hint text
      expect(find.text('Aviso preventivo de pH'), findsOneWidget);
      expect(find.text('Aviso preventivo'), findsOneWidget);
      expect(
        find.text('Pronóstico de tendencia · Actúa antes de salir de rango'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);

      // Critical has a different icon, badge text and hint text
      expect(find.text('Alerta crítica'), findsOneWidget);
      expect(
        find.text('Límite superado · Requiere atención inmediata'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.error_rounded), findsOneWidget);
    });

    testWidgets('foreground push banner differentiates preventive and critical',
        (tester) async {
      await openRouter(tester, initialLocation: '/op/home');

      FcmService.dispatchForegroundMessage(
        title: 'Aviso preventivo de pH',
        body: 'Revisar pronto el Estanque Norte',
        data: {'pondId': '5', 'type': 'WARNING', 'category': 'PREVENTIVE_PH'},
      );
      await tester.pumpAndSettle();

      expect(find.text('AVISO PREVENTIVO'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);

      FcmService.dispatchForegroundMessage(
        title: 'Alerta de Poza: CRITICAL',
        body: 'pH crítico en Estanque Norte',
        data: {'pondId': '5', 'type': 'CRITICAL', 'category': 'THRESHOLD'},
      );
      await tester.pumpAndSettle();

      expect(find.text('ALERTA CRÍTICA'), findsOneWidget);
      expect(find.byIcon(Icons.error_rounded), findsOneWidget);
    });
  });

  group('M8 - Two-tap maintenance recording and detail history', () {
    testWidgets('records maintenance in two taps and updates detail history', (
      tester,
    ) async {
      final now = DateTime.now().toUtc();
      api.forecastResponse = {
        'status': 'OK',
        'measuredAt':
            now.subtract(const Duration(minutes: 2)).toIso8601String(),
        'observedPh': 7.75,
        'predictedPh': 8.02,
        'targetAt': now.add(const Duration(minutes: 4)).toIso8601String(),
        'limit': 8.0,
        'limitType': 'MAX',
        'preventive': true,
        'modelVersion': 'ph-lr-1',
      };

      await openRouter(tester, initialLocation: '/op/pond/5');
      await tester.scrollUntilVisible(
        find.text('Registrar mantenimiento'),
        300,
      );
      await tester.ensureVisible(find.text('Registrar mantenimiento'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Revisar antes de las'), findsOneWidget);
      expect(find.text('Sin mantenimientos registrados.'), findsOneWidget);

      // Tap 1: open two-tap bottom sheet
      await tester.tap(find.text('Registrar mantenimiento'));
      await tester.pumpAndSettle();

      // Tap 2: select care type directly to record
      await tester.tap(find.text('Cambio de agua'));
      await tester.pumpAndSettle();

      expect(api.postedMaintenances.length, 1);
      expect(api.postedMaintenances.first['type'], 'WATER_CHANGE');
      expect(find.text('Cambio de agua'), findsOneWidget);
      expect(find.text('Esperando un nuevo pronóstico'), findsOneWidget);
    });
  });
}
