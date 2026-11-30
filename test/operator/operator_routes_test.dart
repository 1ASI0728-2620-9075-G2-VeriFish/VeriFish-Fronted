import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yaku_frontend/config/operator_routes.dart';

void main() {
  test('every operator route lives under /op/', () {
    final paths =
        operatorRoutes().whereType<GoRoute>().map((route) => route.path);
    expect(paths, contains('/op/home'));
    expect(paths.every((path) => path.startsWith('/op/')), isTrue);
  });
}
