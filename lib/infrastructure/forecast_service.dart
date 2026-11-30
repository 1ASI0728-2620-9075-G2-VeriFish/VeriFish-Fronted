import '../config/api_config.dart';
import '../domain/forecast.dart';
import 'pending_endpoint.dart';

Future<PhForecast> getPhForecast(int pondId) async {
  final data = await getIfAvailable<Map<String, dynamic>>(
      ApiEndpoints.pondForecast(pondId));
  return data == null ? PhForecast.noData : PhForecast.fromJson(data);
}
