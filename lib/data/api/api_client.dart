import 'package:dio/dio.dart';

import '../../core/config.dart';
import 'token_store.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.status, this.offline = false});
  final String message;
  final int? status;
  final bool offline;
  @override
  String toString() => message;
}

/// HTTP client for eparnio-api (`/api/v1`). Adds the bearer token, renews it once on 401,
/// and turns server errors ({"error": {"message", "details"}}) into readable [ApiException]s.
class ApiClient {
  ApiClient(this.tokens, {String? baseUrl})
      : dio = Dio(BaseOptions(
          baseUrl: baseUrl ?? AppConfig.apiUrl,
          connectTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
          contentType: 'application/json',
        )) {
    dio.interceptors.add(QueuedInterceptorsWrapper(
      onRequest: (o, h) {
        final t = tokens.access;
        if (t != null && !o.path.startsWith('/auth/')) o.headers['Authorization'] = 'Bearer $t';
        h.next(o);
      },
      onError: (e, h) async {
        final retried = e.requestOptions.extra['retried'] == true;
        if (e.response?.statusCode == 401 && !retried && tokens.refresh != null && !e.requestOptions.path.startsWith('/auth/')) {
          try {
            await _renew();
            final o = e.requestOptions..extra['retried'] = true;
            o.headers['Authorization'] = 'Bearer ${tokens.access}';
            return h.resolve(await dio.fetch(o));
          } catch (_) {
            await tokens.clear();
          }
        }
        h.next(e);
      },
    ));
  }

  final Dio dio;
  final TokenStore tokens;

  Future<void> _renew() async {
    final r = await dio.post('/auth/refresh/', data: {'refresh': tokens.refresh});
    await tokens.save(access: r.data['access'] as String, refresh: r.data['refresh'] as String?);
  }

  Future<T> _call<T>(Future<Response<dynamic>> Function() run) async {
    try {
      return (await run()).data as T;
    } on DioException catch (e) {
      final data = e.response?.data;
      if (e.response == null) {
        throw ApiException('Pas de connexion au serveur. Vos données restent sur l\'appareil.', offline: true);
      }
      var msg = 'Erreur du serveur (${e.response?.statusCode}).';
      if (data is Map && data['error'] is Map) {
        final err = data['error'] as Map;
        msg = err['message']?.toString() ?? msg;
        final details = err['details'];
        if (details is Map) {
          final first = details.values.firstWhere((v) => v is List && v.isNotEmpty, orElse: () => null);
          if (first is List) msg = first.first.toString();
        } else if (details is List && details.isNotEmpty) {
          msg = details.first.toString();
        }
      }
      throw ApiException(msg, status: e.response?.statusCode);
    }
  }

  // --- Auth ---------------------------------------------------------------
  Future<void> register({required String email, required String password, String fullName = ''}) async {
    await _call<dynamic>(() => dio.post('/auth/register/', data: {'email': email, 'password': password, 'full_name': fullName}));
    await login(email: email, password: password);
  }

  Future<void> login({required String email, required String password}) async {
    final data = await _call<Map<String, dynamic>>(() => dio.post('/auth/login/', data: {'email': email, 'password': password}));
    await tokens.save(access: data['access'] as String, refresh: data['refresh'] as String);
  }

  Future<void> logout() => tokens.clear();

  // --- Data ---------------------------------------------------------------
  Future<Map<String, dynamic>> profile() => _call(() => dio.get('/profile/'));

  Future<List<dynamic>> list(String path) async {
    final out = <dynamic>[];
    String? next = path;
    while (next != null) {
      final data = await _call<dynamic>(() => dio.get(next!));
      if (data is List) return data;
      out.addAll(data['results'] as List);
      next = data['next'] as String?; // absolute URL: Dio ignores baseUrl for it
    }
    return out;
  }

  Future<Map<String, dynamic>> createAccount(Map<String, dynamic> body) => _call(() => dio.post('/accounts/', data: body));
  
  Future<Map<String, dynamic>> deleteAccount(String id) => _call(() => dio.delete('/accounts/$id/'));

  Future<Map<String, dynamic>> push(List<Map<String, dynamic>> operations) =>
      _call(() => dio.post('/sync/push/', data: {'operations': operations}));

  Future<Map<String, dynamic>> pull(String? since) =>
      _call(() => dio.get('/sync/pull/', queryParameters: {if (since != null) 'since': since}));
}
