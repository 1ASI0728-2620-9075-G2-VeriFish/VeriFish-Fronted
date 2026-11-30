import 'package:dio/dio.dart';
import 'http_client.dart';

/// Reads a list or object from an endpoint that may not be available yet.
/// Returns null in that case, so screens can show "no data".
Future<T?> getIfAvailable<T>(String path) async {
  try {
    final res = await httpClient.get<T>(
      path,
      options: Options(extra: {pendingEndpointKey: true}),
    );
    return res.data;
  } on DioException catch (error) {
    final status = error.response?.statusCode;
    if (status == 401 || status == 404) return null;
    rethrow;
  }
}
