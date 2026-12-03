import 'package:dio/dio.dart';

/// Error surfaced to the UI, carrying a human readable message.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.details});

  final String message;
  final int? statusCode;
  final Object? details;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    final status = response?.statusCode;
    final data = response?.data;

    String message;
    if (data is Map && data['detail'] != null) {
      final detail = data['detail'];
      message = detail is String ? detail : detail.toString();
    } else if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout) {
      message = 'Cannot reach the server. Check your connection.';
    } else if (error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      message = 'The server took too long to respond.';
    } else if (status == 401) {
      message = 'Your session expired. Please sign in again.';
    } else if (status == 403) {
      message = 'You do not have access to this action.';
    } else if (status == 404) {
      message = 'That record no longer exists.';
    } else if (status != null && status >= 500) {
      message = 'Something went wrong on the server.';
    } else {
      message = 'Request failed. Please try again.';
    }

    return ApiException(message, statusCode: status, details: data);
  }

  @override
  String toString() => message;
}
