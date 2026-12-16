import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

class DioClient {
  static final DioClient _instance = DioClient._internal();
  factory DioClient() => _instance;

  late final Dio dio;
  final uuid = const Uuid();
  String? _authToken;

  void setAuthToken(String? token) {
    _authToken = token;
    if (token != null && token.isNotEmpty) {
      dio.options.headers['Authorization'] = 'Bearer $token';
    } else {
      dio.options.headers.remove('Authorization');
    }
  }

  String? get authToken => _authToken;

  DioClient._internal() {
    const customApiUrl = String.fromEnvironment('API_URL', defaultValue: '');
    final String hostUrl = customApiUrl.isNotEmpty
        ? customApiUrl
        : (kIsWeb ? 'http://localhost:8080/api/v1' : 'http://10.0.2.2:8080/api/v1');

    dio = Dio(
      BaseOptions(
        baseUrl: hostUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'Content-Type': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          // Attach idempotency header for mutations
          if (options.method == 'POST' || options.method == 'PUT') {
            options.headers['X-Idempotency-Key'] = uuid.v4();
          }
          if (_authToken != null && _authToken!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_authToken';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) {
          return handler.next(e);
        },
      ),
    );
  }
}
