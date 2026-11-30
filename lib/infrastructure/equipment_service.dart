import '../config/api_config.dart';
import '../domain/equipment.dart';
import '../domain/equipment_command.dart';
import 'http_client.dart';
import 'pending_endpoint.dart';

Future<List<Equipment>> getEquipment({int? farmId}) async {
  final res = await httpClient.get(ApiEndpoints.equipmentBase, queryParameters: farmId != null ? {'farmId': farmId} : null);
  final list = res.data as List? ?? [];
  return list.map((e) => Equipment.fromJson(e as Map<String, dynamic>)).toList();
}

Future<Equipment> createEquipment({required int farmId, required String type, required String name, required String physicalCode}) async {
  final res = await httpClient.post(ApiEndpoints.equipmentBase, data: {'farmId': farmId, 'type': type, 'name': name, 'physicalCode': physicalCode});
  return Equipment.fromJson(res.data as Map<String, dynamic>);
}

Future<List<Equipment>> createIoTDevice({required int farmId, required String name, required String physicalCode}) async {
  final res = await httpClient.post('${ApiEndpoints.equipmentBase}/iot-device', data: {'farmId': farmId, 'deviceName': name, 'deviceId': physicalCode});
  final list = res.data as List? ?? [];
  return list.map((e) => Equipment.fromJson(e as Map<String, dynamic>)).toList();
}

Future<void> deleteEquipment(int id) async {
  await httpClient.delete(ApiEndpoints.equipmentById(id));
}

Future<Equipment> linkEquipment(int equipmentId, int pondId) async {
  final res = await httpClient.post(ApiEndpoints.equipmentLink(equipmentId, pondId));
  return Equipment.fromJson(res.data as Map<String, dynamic>);
}

/// Sends the order to the actuator. Returns the queued command when the server
/// reports it, or null otherwise.
Future<EquipmentCommand?> activateActuator(int equipmentId) async {
  final res = await httpClient.post(ApiEndpoints.equipmentCommand(equipmentId));
  final data = res.data;
  return data is Map<String, dynamic> && data['commandId'] != null
      ? EquipmentCommand.fromJson(data)
      : null;
}

/// Recent commands of a pond.
Future<List<EquipmentCommand>> getPondCommands(int pondId) async {
  final list =
      await getIfAvailable<List<dynamic>>(ApiEndpoints.pondCommands(pondId));
  return (list ?? [])
      .map((e) => EquipmentCommand.fromJson(e as Map<String, dynamic>))
      .toList();
}
