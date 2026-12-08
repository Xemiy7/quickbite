import 'dart:async';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../storage/token_store.dart';
import 'api_exception.dart';

typedef Json = Map<String, dynamic>;

/// The successful part of an API response: `data` plus optional pagination `meta`.
class ApiResponse {
  const ApiResponse(this.data, this.meta);

  final dynamic data;
  final Json? meta;

  Json get json => data as Json;
  List<Json> get list => (data as List<dynamic>).cast<Json>();
}

/// Thin wrapper over Dio: base URL and timeouts, bearer tokens, a single-flight token refresh when
/// the access token expires, and mapping of every failure to [ApiException].
class ApiClient {
  ApiClient({required TokenStore tokens, Dio? dio, this.onSessionEnded})
    : _tokens = tokens, // ignore: prefer_initializing_formals
      _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: AppConfig.apiRoot,
              connectTimeout: const Duration(seconds: 10),
              sendTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 15),
              contentType: Headers.jsonContentType,
              responseType: ResponseType.json,
            ),
          );

  final Dio _dio;
  final TokenStore _tokens;

  /// Called when the session can no longer be refreshed (signed out elsewhere, expired, revoked).
  void Function()? onSessionEnded;

  Future<AuthTokens?>? _refreshing;

  Future<ApiResponse> get(
    String path, {
    Map<String, Object?>? query,
    bool auth = true,
  }) => _send('GET', path, query: query, auth: auth);
  Future<ApiResponse> post(String path, {Object? body, bool auth = true}) =>
      _send('POST', path, body: body, auth: auth);
  Future<ApiResponse> put(String path, {Object? body}) => _send('PUT', path, body: body);
  Future<ApiResponse> patch(String path, {Object? body}) => _send('PATCH', path, body: body);
  Future<ApiResponse> delete(String path) => _send('DELETE', path);

  Future<ApiResponse> _send(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    bool auth = true,
    bool isRetry = false,
  }) async {
    final tokens = auth ? await _tokens.read() : null;
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query == null
            ? null
            : {
                for (final e in query.entries)
                  if (e.value != null) e.key: e.value,
              },
        options: Options(
          method: method,
          headers: {
            if (tokens != null) 'Authorization': 'Bearer ${tokens.accessToken}',
          },
        ),
      );
      final payload = response.data;
      if (payload is Json) return ApiResponse(payload['data'], payload['meta'] as Json?);
      return const ApiResponse(null, null); // 204 No Content
    } on DioException catch (e) {
      final error = _map(e);
      if (error.code == 'SESSION_EXPIRED' && tokens != null && !isRetry) {
        final fresh = await _refresh(tokens);
        if (fresh != null) {
          return _send(
            method,
            path,
            query: query,
            body: body,
            auth: auth,
            isRetry: true,
          );
        }
      }
      if (error.isUnauthenticated && tokens != null) {
        await _tokens.clear();
        onSessionEnded?.call();
      }
      throw error;
    }
  }

  /// Exchanges the refresh token once, even if several requests fail at the same moment.
  Future<AuthTokens?> _refresh(AuthTokens stale) {
    return _refreshing ??= () async {
      try {
        final response = await _dio.post<dynamic>(
          '/auth/refresh',
          data: {'refreshToken': stale.refreshToken},
        );
        final data = (response.data as Json)['data'] as Json;
        final fresh = AuthTokens(
          accessToken: data['accessToken'] as String,
          refreshToken: data['refreshToken'] as String,
        );
        await _tokens.write(fresh);
        return fresh;
      } on DioException {
        return null;
      } finally {
        // Let the next expiry trigger a new refresh.
        scheduleMicrotask(() => _refreshing = null);
      }
    }();
  }

  ApiException _map(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiException.timeout;
      case DioExceptionType.connectionError:
        return ApiException.network;
      case DioExceptionType.badResponse:
        final body = e.response?.data;
        final error = body is Json ? body['error'] : null;
        if (error is Json) {
          final fields = <String, List<String>>{};
          final raw = error['fieldErrors'];
          if (raw is Json) {
            for (final entry in raw.entries) {
              fields[entry.key] = (entry.value as List<dynamic>).map((m) => '$m').toList();
            }
          }
          return ApiException(
            code: '${error['code'] ?? 'INTERNAL_ERROR'}',
            message: '${error['message'] ?? ApiException.unknown.message}',
            status: e.response?.statusCode,
            fieldErrors: fields,
            details: error['details'] is Json ? error['details'] as Json : null,
          );
        }
        return ApiException(
          code: 'INTERNAL_ERROR',
          message: ApiException.unknown.message,
          status: e.response?.statusCode,
        );
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return e.error is ApiException ? e.error! as ApiException : ApiException.network;
    }
  }
}
