import '../config/api_config.dart';
import '../domain/edge_connection.dart';
import 'http_client.dart';

/// Credentials of the farm owned by [userId], or null when there is no farm yet.
Future<EdgeCredentials?> getEdgeCredentials(int userId) async {
  final res = await httpClient.get(ApiEndpoints.farmsBase);
  for (final item in res.data as List? ?? []) {
    final farm = item as Map<String, dynamic>;
    if ((farm['ownerId'] as num?)?.toInt() == userId) {
      return EdgeCredentials.fromJson(farm);
    }
  }
  return null;
}

Future<EdgeStatus> getEdgeStatus(int farmId) async {
  final res = await httpClient.get(ApiEndpoints.edgeStatus(farmId));
  return EdgeStatus.fromJson(res.data as Map<String, dynamic>);
}
