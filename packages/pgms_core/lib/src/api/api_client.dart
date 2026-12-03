import 'package:dio/dio.dart';

import 'api_exception.dart';
import 'token_store.dart';

/// Thin wrapper over `dio` that injects the bearer token, transparently
/// refreshes it once on a 401, and normalises errors into [ApiException].
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.tokenStore,
    Dio? dio,
  }) : _dio = dio ?? Dio() {
    _dio.options = BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.extra['skipAuth'] != true) {
            final token = await tokenStore.readAccessToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final isAuthCall = error.requestOptions.path.startsWith('/auth/');
          if (error.response?.statusCode == 401 && !isAuthCall) {
            final refreshed = await _tryRefresh();
            if (refreshed) {
              try {
                final retried = await _retry(error.requestOptions);
                return handler.resolve(retried);
              } on DioException catch (retryError) {
                return handler.next(retryError);
              }
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  final String baseUrl;
  final Dio _dio;
  /// Persists the access and refresh tokens.
  final TokenStore tokenStore;

  /// Invoked when the refresh token is rejected so the app can sign out.
  void Function()? onSessionExpired;

  Dio get dio => _dio;

  Future<bool> _tryRefresh() async {
    final refreshToken = await tokenStore.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
        options: Options(extra: {'skipAuth': true}),
      );
      final data = response.data;
      if (data == null) return false;
      await tokenStore.save(
        accessToken: data['access_token'] as String,
        refreshToken: data['refresh_token'] as String,
      );
      return true;
    } on DioException {
      await tokenStore.clear();
      onSessionExpired?.call();
      return false;
    }
  }

  Future<Response<dynamic>> _retry(RequestOptions options) async {
    final token = await tokenStore.readAccessToken();
    final headers = Map<String, dynamic>.from(options.headers)
      ..['Authorization'] = 'Bearer $token';
    return _dio.fetch<dynamic>(
      options.copyWith(headers: headers, extra: {...options.extra, 'retried': true}),
    );
  }

  Future<T> _run<T>(Future<Response<dynamic>> Function() request, T Function(dynamic) parse) async {
    try {
      final response = await request();
      return parse(response.data);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? query,
    required T Function(dynamic) parse,
  }) =>
      _run(() => _dio.get<dynamic>(path, queryParameters: query), parse);

  Future<T> post<T>(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    required T Function(dynamic) parse,
  }) =>
      _run(() => _dio.post<dynamic>(path, data: body, queryParameters: query), parse);

  Future<T> patch<T>(
    String path, {
    Object? body,
    required T Function(dynamic) parse,
  }) =>
      _run(() => _dio.patch<dynamic>(path, data: body), parse);

  Future<T> put<T>(
    String path, {
    Object? body,
    required T Function(dynamic) parse,
  }) =>
      _run(() => _dio.put<dynamic>(path, data: body), parse);

  Future<void> delete(String path) =>
      _run(() => _dio.delete<dynamic>(path), (_) {});

  Future<T> upload<T>(
    String path, {
    required String filePath,
    required String field,
    Map<String, dynamic>? query,
    required T Function(dynamic) parse,
  }) async {
    final form = FormData();
    form.files.add(MapEntry(
      field,
      await MultipartFile.fromFile(filePath, filename: filePath.split('/').last),
    ));
    return _run(
      () => _dio.post<dynamic>(
        path,
        data: form,
        queryParameters: query,
        options: Options(contentType: 'multipart/form-data'),
      ),
      parse,
    );
  }
}
