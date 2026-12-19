import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

final dioClientProvider = Provider<DioClient>((ref) => DioClient());

class DioClient {
  static final DioClient _instance = DioClient._internal();
  factory DioClient() => _instance;

  late final Dio dio;
  final uuid = const Uuid();
  String? _authToken;
  VoidCallback? onUnauthorized;
  bool _isWarmingUp = false;

  void setAuthToken(String? token) {
    _authToken = token;
    if (token != null && token.isNotEmpty) {
      dio.options.headers['Authorization'] = 'Bearer $token';
    } else {
      dio.options.headers.remove('Authorization');
    }
  }

  String? get authToken => _authToken;

  String get _healthUrl {
    final base = dio.options.baseUrl;
    if (base.endsWith('/api/v1')) {
      return '${base.substring(0, base.length - '/api/v1'.length)}/health';
    }
    if (base.endsWith('/api/v1/')) {
      return '${base.substring(0, base.length - '/api/v1/'.length)}/health';
    }
    return '$base/health';
  }

  /// Quietly wakes up the backend (e.g., Render free-tier cold start) in the background on app launch.
  Future<void> warmUpServer() async {
    if (_isWarmingUp) return;
    _isWarmingUp = true;
    try {
      await dio.getUri(
        Uri.parse(_healthUrl),
        options: Options(
          sendTimeout: const Duration(seconds: 45),
          receiveTimeout: const Duration(seconds: 60),
          extra: const {'skip_auth_check': true},
        ),
      );
    } catch (_) {
      // Best-effort warmup; actual user requests still have their own retry & error handling.
    } finally {
      _isWarmingUp = false;
    }
  }

  bool _isTransientColdStartError(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return true;
    }
    final code = e.response?.statusCode;
    return code == 502 || code == 503 || code == 504;
  }

  DioClient._internal() {
    const customApiUrl = String.fromEnvironment('API_URL', defaultValue: '');
    final String hostUrl = customApiUrl.isNotEmpty
        ? customApiUrl
        : 'https://swiftroute-0971.onrender.com/api/v1';

    dio = Dio(
      BaseOptions(
        baseUrl: hostUrl,
        connectTimeout: const Duration(seconds: 45),
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 60),
        headers: {
          'Content-Type': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          // Attach idempotency header for mutations (preserve existing key on retry)
          if (options.method == 'POST' || options.method == 'PUT') {
            options.headers['X-Idempotency-Key'] ??= uuid.v4();
          }
          if (_authToken != null && _authToken!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_authToken';
          } else {
            options.headers.remove('Authorization');
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          final req = e.requestOptions;

          // 1. Automatic 1-time retry for Render cold-start / transient network hiccups
          final alreadyRetried = req.extra['retried'] == true;
          final isLocalTestStub = req.baseUrl.contains('test.local');
          if (!alreadyRetried && !isLocalTestStub && _isTransientColdStartError(e)) {
            req.extra['retried'] = true;
            await Future<void>.delayed(const Duration(milliseconds: 1200));
            try {
              final retryResp = await dio.fetch<dynamic>(req);
              return handler.resolve(retryResp);
            } on DioException catch (retryErr) {
              return handler.next(retryErr);
            }
          }

          // 2. If an authenticated session receives 401 on a protected endpoint, clear dead token cleanly
          final status = e.response?.statusCode;
          final isAuthEndpoint = req.path.contains('/auth/login') ||
              req.path.contains('/auth/register') ||
              req.path.contains('/auth/google') ||
              req.path.contains('/deliveries/'); // OTP mismatch returns 401 on /deliveries/:id/*/verify!
          final skipCheck = req.extra['skip_auth_check'] == true;
          if (status == 401 && !isAuthEndpoint && !skipCheck && _authToken != null && _authToken!.isNotEmpty) {
            final msg = (e.response?.data is Map) ? (e.response?.data['error']?.toString() ?? '') : '';
            if (msg.contains('token') || msg.contains('authorization') || msg.contains('unauthenticated')) {
              onUnauthorized?.call();
            }
          }

          return handler.next(e);
        },
      ),
    );
  }
}
