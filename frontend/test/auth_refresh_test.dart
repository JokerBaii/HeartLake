import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/data/datasources/api_client.dart';
import 'package:heart_lake/data/datasources/auth_service.dart';
import 'package:heart_lake/utils/app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RefreshMockAdapter implements HttpClientAdapter {
  int calls = 0;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      '{"code": 0, "data": {"expires_at": 1798181409, "refresh_expires_at": 1800687009, "refresh_token": "rt_new_$calls", "session_id": "sess-1", "token": "v4.local.newtoken_$calls", "user_id": "anonymous_123"}, "message": "Token刷新成功"}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

void main() {
  test('refreshToken coalesces concurrent calls and resolves without self-await',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final store = <String, String>{
      'user_token': 'v4.local.oldtoken',
      'refresh_token': 'rt_old',
      'user_id': 'anonymous_123',
      'session_id': 'sess-1',
    };

    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = call.arguments as Map? ?? {};
        final key = args['key']?.toString();
        switch (call.method) {
          case 'read':
            return store[key];
          case 'write':
            if (key != null) store[key] = args['value']?.toString() ?? '';
            return null;
          case 'delete':
            store.remove(key);
            return null;
          default:
            return null;
        }
      },
    );

    appConfig.initialize();
    final adapter = _RefreshMockAdapter();
    ApiClient().dio.httpClientAdapter = adapter;

    final authService = AuthService();
    final results = await Future.wait([
      authService.refreshToken(),
      authService.refreshToken(),
    ]).timeout(const Duration(seconds: 3));

    expect(adapter.calls, 1);
    expect(results[0]['success'], isTrue);
    expect(results[1]['success'], isTrue);
    expect(store['user_token'], 'v4.local.newtoken_1');
    expect(store['refresh_token'], 'rt_new_1');

    // Subsequent refresh after completion should issue a fresh request
    final next = await authService
        .refreshToken()
        .timeout(const Duration(seconds: 3));
    expect(adapter.calls, 2);
    expect(next['success'], isTrue);
    expect(store['refresh_token'], 'rt_new_2');
  });
}
