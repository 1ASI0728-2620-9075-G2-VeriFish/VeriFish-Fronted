import 'server_time.dart';

enum CommandStatus { pending, executed, failed, expired, unknown }

/// An order sent to an actuator and executed by the Edge.
class EquipmentCommand {
  final String commandId;
  final String command;
  final CommandStatus status;
  final String createdAt;

  const EquipmentCommand({
    required this.commandId,
    required this.command,
    required this.status,
    required this.createdAt,
  });

  factory EquipmentCommand.fromJson(Map<String, dynamic> j) => EquipmentCommand(
        commandId: j['commandId']?.toString() ?? '',
        command: j['command']?.toString() ?? '',
        status: CommandStatus.values.firstWhere(
          (status) => status.name.toUpperCase() == j['status'],
          orElse: () => CommandStatus.unknown,
        ),
        createdAt: asUtcTimestamp(j['createdAt']?.toString() ?? ''),
      );
}
