/// Data an administrator needs to connect the farm Edge to the cloud.
class EdgeCredentials {
  final int farmId;
  final String farmKey;

  const EdgeCredentials({required this.farmId, required this.farmKey});

  factory EdgeCredentials.fromJson(Map<String, dynamic> json) => EdgeCredentials(
        farmId: (json['id'] as num).toInt(),
        farmKey: json['farmToken']?.toString() ?? '',
      );

  /// Single code the administrator pastes in the Edge panel to connect it: `<farmId>:<farmKey>`.
  String get pairingCode => '$farmId:$farmKey';

  /// Lines for the `.env` file of the Edge. [apiUrl] is the web API address, ending in `/api`.
  String toEnvFile(String apiUrl) {
    final server = serverUrl(apiUrl);
    return 'API_BASE_URL=$server\n'
        'API_URL=$server/api/v1/telemetry/manual-ingest\n'
        'FARM_ID=$farmId\n'
        'FARM_TOKEN=$farmKey\n';
  }

  static String serverUrl(String apiUrl) => apiUrl.replaceFirst(RegExp(r'/api/?$'), '');
}

/// Last contact of the farm Edge.
class EdgeStatus {
  final bool connected;
  final DateTime? lastSeenAt;

  const EdgeStatus({required this.connected, this.lastSeenAt});

  factory EdgeStatus.fromJson(Map<String, dynamic> json) => EdgeStatus(
        connected: json['connected'] == true,
        lastSeenAt: DateTime.tryParse(json['lastSeenAt']?.toString() ?? ''),
      );
}
