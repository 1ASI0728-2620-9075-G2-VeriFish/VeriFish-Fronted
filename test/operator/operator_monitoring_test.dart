import 'dart:async';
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
import 'package:yaku_frontend/presentation/pages/operator/operator_equipment_page.dart';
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

class _OperatorApiStub implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  Completer<void>? pondsGate;
  bool offline = false;
  int pondsStatus = 200;
  int notificationsStatus = 200;
  int equipmentStatus = 200;

  List<Map<String, dynamic>> ponds = [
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

  List<Map<String, dynamic>> telemetry = [
    {
      'sensorType': 'TEMPERATURE',
      'measurement': {'value': 24.5, 'unit': 'C'},
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    },
    {
      'sensorType': 'PH',
      'measurement': {'value': 7.2, 'unit': ''},
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    },
    {
      'sensorType': 'TURBIDITY',
      'measurement': {'value': 2.1, 'unit': 'NTU'},
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    },
    {
      'sensorType': 'ICA',
      'measurement': {'value': 82.0, 'unit': 'pts'},
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    },
  ];

  List<Map<String, dynamic>> historical = [];
  List<Map<String, dynamic>> notifications = [];
  List<Map<String, dynamic>> equipment = [];
  List<Map<String, dynamic>> pondCommands = [];
  String? nextCommandStatus;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);

    if (options.path.startsWith('/v1/ponds/operator/') && pondsGate != null) {
      await pondsGate!.future;
    }

    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        message: 'No network',
      );
    }

    var status = 200;
    dynamic data = [];

    if (options.path == '/v1/farms/me') {
      data = {'id': 1, 'ownerId': 7, 'name': 'Granja Andina'};
    } else if (options.path.startsWith('/v1/ponds/operator/')) {
      status = pondsStatus;
      data = pondsStatus == 200 ? ponds : {'message': 'Server error'};
    } else if (options.path == '/v1/ponds/5') {
      status = pondsStatus;
      data = pondsStatus == 200 ? ponds.first : {'message': 'Not found'};
    } else if (options.path == '/v1/telemetry/ponds/5/status') {
      data = telemetry;
    } else if (options.path == '/v1/telemetry/ponds/5/historical') {
      data = historical;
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
    } else if (options.path == '/v1/users/12/notifications') {
      status = notificationsStatus;
      data = notificationsStatus == 200 ? notifications : {'message': 'Error'};
    } else if (options.path == '/v1/equipment') {
      status = equipmentStatus;
      data = equipmentStatus == 200 ? equipment : {'message': 'Error'};
    } else if (options.path == '/v1/ponds/5/commands') {
      data = pondCommands;
    } else if (options.method == 'POST' &&
        options.path.endsWith('/command')) {
      final cmd = {
        'commandId': 'cmd-101',
        'command': 'ACTIVATE',
        'status': nextCommandStatus ?? 'PENDING',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      };
      pondCommands = [cmd];
      data = cmd;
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
  late _OperatorApiStub api;
  late HttpClientAdapter originalAdapter;
  late _OperatorAuth auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FcmService.resetForTesting();
    originalAdapter = httpClient.httpClientAdapter;
    api = _OperatorApiStub();
    httpClient.httpClientAdapter = api;
    auth = _OperatorAuth();
  });

  tearDown(() async {
    await FcmService.resetForTesting();
    auth.dispose();
    httpClient.httpClientAdapter = originalAdapter;
  });

  GoRouter buildTestRouter({
    required String initialLocation,
    Duration equipmentPollInterval = const Duration(seconds: 4),
  }) {
    return GoRouter(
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
        GoRoute(
          path: '/op/equipment',
          builder: (_, _) =>
              OperatorEquipmentPage(pollInterval: equipmentPollInterval),
        ),
      ],
    );
  }

  Future<GoRouter> openRouter(
    WidgetTester tester, {
    required String initialLocation,
    bool settle = true,
    Duration equipmentPollInterval = const Duration(seconds: 4),
  }) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = buildTestRouter(
      initialLocation: initialLocation,
      equipmentPollInterval: equipmentPollInterval,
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
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    return router;
  }

  group('M2 - OperatorHomePage states', () {
    testWidgets('shows loading, then empty state when no ponds are assigned', (
      tester,
    ) async {
      api.ponds = [];
      api.pondsGate = Completer<void>();

      await openRouter(tester, initialLocation: '/op/home', settle: false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      api.pondsGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('No tienes estanques asignados'), findsOneWidget);
    });

    testWidgets('shows offline state on connection error and retries cleanly', (
      tester,
    ) async {
      api.offline = true;
      await openRouter(tester, initialLocation: '/op/home');

      expect(find.text('Sin conexión a internet'), findsOneWidget);
      expect(find.text('No tienes estanques asignados'), findsNothing);

      api.offline = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('Estanque Norte'), findsOneWidget);
      expect(find.text('NORMAL'), findsOneWidget);
      expect(find.textContaining('Última lectura:'), findsOneWidget);
    });

    testWidgets('shows server error state distinct from empty state', (
      tester,
    ) async {
      api.pondsStatus = 500;
      await openRouter(tester, initialLocation: '/op/home');

      expect(find.text('No se pudieron cargar tus estanques.'), findsOneWidget);
      expect(find.text('No tienes estanques asignados'), findsNothing);
    });
  });

  group('M3 - OperatorPondDetailPage web parity', () {
    testWidgets('renders pH, temperature, turbidity and ICA with ranges', (
      tester,
    ) async {
      await openRouter(tester, initialLocation: '/op/pond/5');

      expect(find.text('Estanque Norte'), findsOneWidget);
      expect(find.text('24.50'), findsOneWidget);
      expect(find.text('7.20'), findsOneWidget);
      expect(find.text('2.10'), findsOneWidget);
      expect(find.text('82.0'), findsOneWidget);
      expect(find.textContaining('Rango:'), findsWidgets);
    });

    testWidgets('shows SIN DATOS instead of invented values when no telemetry', (
      tester,
    ) async {
      api.telemetry = [];
      await openRouter(tester, initialLocation: '/op/pond/5');

      expect(find.text('SIN DATOS'), findsWidgets);
      expect(find.text('--'), findsWidgets);
    });
  });

  group('M4 - Alerts and push navigation', () {
    test('extracts pondId and target route from push payload', () {
      expect(FcmService.extractPondId({'pondId': '5'}), 5);
      expect(FcmService.extractPondId({'pond_id': 9}), 9);
      expect(FcmService.extractPondId({}), isNull);
      expect(FcmService.routeForMessageData({'pondId': '5'}), '/op/pond/5');
      expect(FcmService.routeForMessageData({}), '/op/alerts');
    });

    testWidgets('tapping an alert opens the pond detail screen', (
      tester,
    ) async {
      api.notifications = [
        {
          'id': 1,
          'type': 'CRITICAL',
          'message': 'Temperatura fuera de rango',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'triggerSensorType': 'TEMPERATURE',
          'triggerValue': 33.4,
          'pondId': 5,
          'category': 'THRESHOLD',
        },
      ];

      final router = await openRouter(tester, initialLocation: '/op/alerts');
      expect(find.text('Estanque Norte'), findsOneWidget);

      await tester.tap(find.text('Temperatura fuera de rango'));
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.path, '/op/pond/5');
    });

    testWidgets('push tapped from terminated app opens pond automatically', (
      tester,
    ) async {
      FcmService.dispatchOpenedMessage({'pondId': '5'});
      final router = await openRouter(tester, initialLocation: '/op/home');

      expect(router.routerDelegate.currentConfiguration.uri.path, '/op/pond/5');
    });

    testWidgets('push tapped from background navigates to pond', (
      tester,
    ) async {
      final router = await openRouter(tester, initialLocation: '/op/home');
      expect(router.routerDelegate.currentConfiguration.uri.path, '/op/home');

      FcmService.dispatchOpenedMessage({'pondId': '5'});
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.path, '/op/pond/5');
    });

    testWidgets('foreground push shows banner action that opens pond', (
      tester,
    ) async {
      final router = await openRouter(tester, initialLocation: '/op/home');

      FcmService.dispatchForegroundMessage(
        title: 'Alerta de Poza: CRITICAL',
        body: 'pH fuera de rango',
        data: {'pondId': '5', 'type': 'CRITICAL', 'category': 'THRESHOLD'},
      );
      await tester.pumpAndSettle();

      expect(find.text('Ver estanque'), findsOneWidget);
      await tester.tap(find.text('Ver estanque'));
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.path, '/op/pond/5');
    });
  });

  group('M5 - OperatorEquipmentPage command status', () {
    testWidgets('sends actuator order and transitions from Pending to Executed', (
      tester,
    ) async {
      api.equipment = [
        {
          'id': 41,
          'farmId': 1,
          'pondId': 5,
          'type': 'ACTUATOR',
          'status': 'LINKED',
          'name': 'Bomba Aireadora 1',
          'physicalCode': 'YAKU-MOV-001-P1',
        },
      ];
      api.pondCommands = [];

      await openRouter(
        tester,
        initialLocation: '/op/equipment',
        equipmentPollInterval: const Duration(milliseconds: 100),
      );

      expect(find.text('Bomba Aireadora 1'), findsOneWidget);
      expect(find.text('Enviar orden'), findsOneWidget);

      await tester.tap(find.text('Enviar orden'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Pendiente'), findsWidgets);

      // Edge completes the command before next poll.
      api.pondCommands = [
        {
          'commandId': 'cmd-101',
          'command': 'ACTIVATE',
          'status': 'EXECUTED',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        },
      ];

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.text('Ejecutada'), findsWidgets);
    });
  });
}
