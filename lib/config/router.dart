import 'package:go_router/go_router.dart';
import '../infrastructure/auth_provider.dart';
import '../presentation/pages/auth/login_page.dart';
import '../presentation/pages/auth/register_page.dart';
import '../presentation/pages/admin/dashboard_page.dart';
import '../presentation/pages/admin/ponds_page.dart';
import '../presentation/pages/admin/pond_detail_page.dart';
import '../presentation/pages/admin/equipment_page.dart';
import '../presentation/pages/admin/operators_page.dart';
import '../presentation/pages/admin/notifications_page.dart';
import '../presentation/pages/admin/settings_page.dart';
import '../presentation/pages/admin/subscriptions_page.dart';
import '../presentation/pages/admin/parameters_page.dart';
import '../presentation/pages/admin/traceability_page.dart';
import '../presentation/pages/public/verify_page.dart';
import 'operator_routes.dart';

GoRouter buildRouter(AuthProvider auth) {
  return GoRouter(
    refreshListenable: auth,
    redirect: (context, state) {
      final loggedIn = auth.isAuthenticated;
      final isOperator = auth.user?.role == 'OPERATOR';
      final loc = state.matchedLocation;

      // Anyone can verify a certificate from its QR, with or without a session.
      if (loc.startsWith('/verify/')) return null;

      final isAuth = loc == '/login' || loc == '/register';

      if (!loggedIn && !isAuth) return '/login';
      if (loggedIn && isAuth) return isOperator ? '/op/home' : '/dashboard';

      // Enforce role separation: OPERATOR can't access admin routes and vice versa
      if (loggedIn && isOperator && !loc.startsWith('/op/')) return '/op/home';
      if (loggedIn && !isOperator && loc.startsWith('/op/')) return '/dashboard';

      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterPage()),

      // Admin routes
      GoRoute(path: '/dashboard', builder: (_, __) => const DashboardPage()),
      GoRoute(path: '/estanques', builder: (_, __) => const PondsPage()),
      GoRoute(
        path: '/estanques/:id',
        builder: (_, state) => PondDetailPage(pondId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(path: '/equipos', builder: (_, __) => const EquipmentPage()),
      GoRoute(path: '/operadores', builder: (_, __) => const OperatorsPage()),
      GoRoute(path: '/notificaciones', builder: (_, __) => const NotificationsPage()),
      GoRoute(path: '/configuracion', builder: (_, __) => const SettingsPage()),
      GoRoute(path: '/parametros', builder: (_, __) => const ParametersPage()),
      GoRoute(path: '/suscripciones', builder: (_, __) => const SubscriptionsPage()),
      GoRoute(path: '/trazabilidad', builder: (_, __) => const TraceabilityPage()),

      // Public page opened by the QR of a certificate
      GoRoute(
        path: '/verify/:code',
        builder: (_, state) => VerifyPage(publicCode: state.pathParameters['code']!),
      ),

      // Operator mobile routes
      ...operatorRoutes(),
    ],
    initialLocation: '/login',
  );
}
