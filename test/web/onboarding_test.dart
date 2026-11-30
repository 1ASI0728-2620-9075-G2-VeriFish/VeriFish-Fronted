import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaku_frontend/infrastructure/auth_service.dart';
import 'package:yaku_frontend/infrastructure/http_client.dart';
import 'package:yaku_frontend/infrastructure/pond_service.dart';
import 'package:yaku_frontend/utils/token_storage.dart';

class ApiStub implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  dynamic data = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body,
      Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(data), 200,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ApiStub api;
  late HttpClientAdapter originalAdapter;

  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'yaku_access_token': 'old-token', 'yaku_user_id': 7});
    originalAdapter = httpClient.httpClientAdapter;
    api = ApiStub();
    httpClient.httpClientAdapter = api;
  });
  tearDown(() => httpClient.httpClientAdapter = originalAdapter);

  test('refreshing the session replaces the token and keeps the user', () async {
    api.data = {'token': 'new-token'};
    await refreshSession();
    expect(api.requests.single.path, '/v1/users/refresh');
    expect(await TokenStorage.getToken(), 'new-token');
    expect(await TokenStorage.getUserId(), 7);
  });

  test('a refresh without token fails and keeps the previous one', () async {
    api.data = <String, dynamic>{};
    await expectLater(refreshSession(), throwsStateError);
    expect(await TokenStorage.getToken(), 'old-token');
  });

  test('operators are requested for one farm only', () async {
    api.data = [
      {'id': 1, 'roles': ['OPERATOR']},
      {'id': 2, 'roles': ['ADMIN']},
    ];
    final operators = await getOperators(5);
    expect(api.requests.single.path, '/v1/users?farmId=5');
    expect(operators.map((o) => o['id']), [1]);
  });
}
