import 'package:go_router/go_router.dart';
import '../presentation/pages/operator/operator_alerts_page.dart';
import '../presentation/pages/operator/operator_equipment_page.dart';
import '../presentation/pages/operator/operator_history_page.dart';
import '../presentation/pages/operator/operator_home_page.dart';
import '../presentation/pages/operator/operator_pond_detail_page.dart';
import '../presentation/pages/operator/operator_profile_page.dart';

/// Routes of the operator app. Every path starts with `/op/`, which is what the
/// role redirect in `router.dart` relies on.
List<RouteBase> operatorRoutes() => [
  GoRoute(path: '/op/home', builder: (_, _) => const OperatorHomePage()),
  GoRoute(
    path: '/op/pond/:id',
    builder: (_, state) =>
        OperatorPondDetailPage(pondId: int.parse(state.pathParameters['id']!)),
  ),
  GoRoute(
    path: '/op/history/:id',
    builder: (_, state) =>
        OperatorHistoryPage(pondId: int.parse(state.pathParameters['id']!)),
  ),
  GoRoute(path: '/op/alerts', builder: (_, _) => const OperatorAlertsPage()),
  GoRoute(
    path: '/op/equipment',
    builder: (_, _) => const OperatorEquipmentPage(),
  ),
  GoRoute(path: '/op/profile', builder: (_, _) => const OperatorProfilePage()),
];
