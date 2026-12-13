import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

class DioClient {
  late final Dio dio;
  final uuid = const Uuid();

  static const String devBearerToken =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJhdWQiOiJzd2lmdHJvdXRlLWFwaSIsImV4cCI6MTgyODYyOTgzOCwiaXNzIjoic3dpZnRyb3V0ZS1hdXRoIiwibmJmIjoxNzk3MDkwMjM4LCJyb2xlIjoiQ1VTVE9NRVIiLCJzdWIiOiI2NTAxMjM0NTY3ODkwMTIzNDU2Nzg5MDEifQ.d1TVIdux7G5nMVFSdbIuGCxIAru9jdrb0qrq5djkzIA';

  DioClient() {
    final String hostUrl = kIsWeb ? 'http://localhost:8080/api/v1' : 'http://10.0.2.2:8080/api/v1';

    dio = Dio(
      BaseOptions(
        baseUrl: hostUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $devBearerToken',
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
          if (!options.headers.containsKey('Authorization')) {
            options.headers['Authorization'] = 'Bearer $devBearerToken';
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
