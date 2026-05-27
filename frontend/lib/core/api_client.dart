import 'package:dio/dio.dart';
import '../core/constants.dart';

/// Singleton Dio client configured with:
/// - Base URL from constants
/// - Timeout values
/// - Logging interceptor (debug mode)
/// - JSON content-type headers
Dio createDioClient() {
  final dio = Dio(
    BaseOptions(
      baseUrl: kBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Content-Type': 'application/json'},
    ),
  );

  // Logging interceptor — remove or guard with kReleaseMode in production
  dio.interceptors.add(
    LogInterceptor(
      requestBody: true,
      responseBody: true,
      error: true,
    ),
  );

  return dio;
}
