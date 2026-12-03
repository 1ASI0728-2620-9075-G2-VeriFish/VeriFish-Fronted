import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaku_frontend/config/operator_routes.dart';
import 'package:yaku_frontend/domain/user.dart';
import 'package:yaku_frontend/infrastructure/auth_provider.dart';
import 'package:yaku_frontend/infrastructure/fcm_service.dart';
import 'package:yaku_frontend/infrastructure/http_client.dart';
import 'package:yaku_frontend/l10n/app_localizations.dart';

class _TestOperatorAuth extends AuthProvider {
  bool loggedOut = false;

  @override
  User? get user => loggedOut
      ? null
      : const User(
          id: 12,
          username: 'operario',
          firstName: 'Carlos',
          lastName: 'Lopez',
          email: 'carlos@example.com',
          role: 'OPERATOR',
        );

  @override
  Future<void> logout() async {
    loggedOut = true;
    notifyListeners();
  }
}

class _QualityApiStub implements HttpClientAdapter {
  int passwordChanges = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancelFuture,
  ) async {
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
          'sensorType': 'TEMPERATURE',
          'measurement': {'value': 22.0, 'unit': 'C'},
          'timestamp': DateTime.now().toUtc().toIso8601String(),
        },
        {
          'sensorType': 'PH',
          'measurement': {'value': 7.1, 'unit': ''},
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
      data = {'status': 'NO_DATA'};
    } else if (options.path == '/v1/ponds/5/maintenance') {
      data = [];
    } else if (options.path == '/v1/users/12/notifications') {
      data = [
        {
          'id': 1,
          'type': 'CRITICAL',
          'message': 'Temperature high',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'triggerSensorType': 'TEMPERATURE',
          'pondId': 5,
          'category': 'THRESHOLD',
        },
      ];
    } else if (options.path == '/v1/users/12/password') {
      passwordChanges++;
      data = {'ok': true};
    } else if (options.path == '/v1/equipment') {
      data = [
        {
          'id': 41,
          'farmId': 1,
          'pondId': 5,
          'type': 'ACTUATOR',
          'status': 'LINKED',
          'name': 'Bomba 1',
          'physicalCode': 'YAKU-MOV-001',
        },
      ];
    } else if (options.path == '/v1/ponds/5/commands') {
      data = [];
    }

    return ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _QualityApiStub api;
  late HttpClientAdapter originalAdapter;
  late _TestOperatorAuth auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FcmService.resetForTesting();
    originalAdapter = httpClient.httpClientAdapter;
    api = _QualityApiStub();
    httpClient.httpClientAdapter = api;
    auth = _TestOperatorAuth();
  });

  tearDown(() async {
    await FcmService.resetForTesting();
    auth.dispose();
    httpClient.httpClientAdapter = originalAdapter;
  });

  Future<GoRouter> openApp(
    WidgetTester tester, {
    required Locale locale,
    String initialLocation = '/op/home',
  }) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Center(child: Text('LOGIN'))),
        ),
        ...operatorRoutes(),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp.router(
          locale: locale,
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

  group('M9 - Profile, en_US / es_419 localization, Semantics & touch targets',
      () {
    testWidgets('renders operator screens in en_US without Spanish leftovers', (
      tester,
    ) async {
      await openApp(tester, locale: const Locale('en', 'US'));

      expect(find.text('My ponds'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Alerts'), findsOneWidget);
      expect(find.text('Equipment'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('Mis Estanques'), findsNothing);

      // Navigate to Alerts and check English alert title
      await tester.tap(find.text('Alerts'));
      await tester.pumpAndSettle();
      expect(find.text('Critical alert: Temperature'), findsOneWidget);

      // Navigate to Profile and check English profile UI
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('My profile'), findsOneWidget);
      expect(find.text('Change password'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.text('ALERTS RECEIVED'), findsOneWidget);
      expect(find.text('01'), findsOneWidget);
    });

    testWidgets('profile validates and updates password, and signs out', (
      tester,
    ) async {
      final router = await openApp(
        tester,
        locale: const Locale('es', '419'),
        initialLocation: '/op/profile',
      );

      expect(find.text('Mi perfil'), findsOneWidget);
      expect(find.text('OPERARIO'), findsOneWidget);

      // Verify >=48dp touch targets on main profile actions
      final changePwSize = tester.getSize(
        find.widgetWithText(ElevatedButton, 'Cambiar contraseña'),
      );
      final logoutSize = tester.getSize(
        find.widgetWithText(TextButton, 'Cerrar sesión'),
      );
      expect(changePwSize.height, greaterThanOrEqualTo(48));
      expect(logoutSize.height, greaterThanOrEqualTo(48));

      // Open password modal and test validation + submission
      await tester.tap(find.text('Cambiar contraseña'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Actualizar contraseña'));
      await tester.pumpAndSettle();
      expect(find.text('Completa todos los campos'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'oldpass');
      await tester.enterText(find.byType(TextField).at(1), 'newpass123');
      await tester.enterText(find.byType(TextField).at(2), 'mismatch');
      await tester.tap(find.text('Actualizar contraseña'));
      await tester.pumpAndSettle();
      expect(find.text('Las contraseñas nuevas no coinciden'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(2), 'newpass123');
      await tester.tap(find.text('Actualizar contraseña'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(api.passwordChanges, 1);

      // Sign out navigates to /login
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(auth.loggedOut, isTrue);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/login');
    });

    testWidgets('touch targets are >= 48dp across navigation and history tabs',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await openApp(
          tester,
          locale: const Locale('es', '419'),
          initialLocation: '/op/history/5',
        );

        for (final label in ['Hoy', '7 Días', '15 Días', 'Personalizado']) {
          final tabFinder = find.ancestor(
            of: find.text(label),
            matching: find.byType(GestureDetector),
          );
          expect(
            tester.getSize(tabFinder.first).height,
            greaterThanOrEqualTo(48),
          );
        }

        for (final tab in ['Inicio', 'Alertas', 'Equipos', 'Perfil']) {
          expect(find.bySemanticsLabel(tab), findsWidgets);
        }
      } finally {
        handle.dispose();
      }
    });
  });

  group('M10 - Complete operator end-to-end navigation flow', () {
    testWidgets('navigates Home -> Pond -> History -> Alerts -> Equipment -> Profile',
        (tester) async {
      final router = await openApp(
        tester,
        locale: const Locale('es', '419'),
        initialLocation: '/op/home',
      );

      // Home -> Pond detail
      await tester.tap(find.text('Estanque Norte'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/op/pond/5');

      // Pond detail -> History
      await tester.scrollUntilVisible(
        find.text('Ver historial completo'),
        300,
      );
      await tester.ensureVisible(find.text('Ver historial completo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver historial completo'));
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/op/history/5',
      );

      // History -> Back to Pond detail
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/op/pond/5');

      // Bottom tabs: Alerts -> Equipment -> Profile
      await tester.tap(find.text('Alertas'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/op/alerts');

      await tester.tap(find.text('Equipos'));
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/op/equipment',
      );

      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/op/profile',
      );
    });
  });
}
