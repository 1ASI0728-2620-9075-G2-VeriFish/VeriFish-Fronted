import '../config/api_config.dart';
import 'http_client.dart';

class Farm {
  final int id;
  final String name;
  final int ownerId;
  final String address;
  const Farm({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.address,
  });
  factory Farm.fromJson(Map<String, dynamic> j) => Farm(
    id: j['id'] as int,
    name: j['name']?.toString() ?? '',
    ownerId: (j['ownerId'] as num?)?.toInt() ?? 0,
    address: j['address']?.toString() ?? '',
  );
}

Future<Farm?> getOwnedFarm(int userId) async {
  final response = await httpClient.get(ApiEndpoints.farmsBase);
  final farms = (response.data as List? ?? []).map(
    (item) => Farm.fromJson(item as Map<String, dynamic>),
  );
  for (final farm in farms) {
    if (farm.ownerId == userId) return farm;
  }
  return null;
}

/// Farm of the signed-in user, available to both administrators and operators.
Future<Farm?> getUserFarm() async {
  try {
    final res = await httpClient.get(ApiEndpoints.ownFarm);
    return Farm.fromJson(res.data as Map<String, dynamic>);
  } catch (_) {
    return null;
  }
}

Future<Farm> createFarm({required String name, required String address}) async {
  final res = await httpClient.post(
    ApiEndpoints.farmsBase,
    data: {'name': name, 'address': address},
  );
  return Farm.fromJson(res.data as Map<String, dynamic>);
}

Future<String> generateFarmToken(int farmId) async {
  final res = await httpClient.post(ApiEndpoints.createFarmToken(farmId));
  return (res.data['token'] ?? '') as String;
}
