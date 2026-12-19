import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/core/database/database.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/role_controller.dart';
import 'package:swiftroute/features/courier_flow/active_delivery_screen.dart';
import 'package:swiftroute/features/courier_flow/outbox_sync_controller.dart' show databaseProvider;
import 'package:swiftroute/features/customer_flow/deliveries_screen.dart' show deliveriesProvider;
import 'package:swiftroute/services/payment_service.dart';

class _StubHttpAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;
  _StubHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('Phase 2 Integration Tests', () {
    late HttpClientAdapter originalAdapter;

    setUp(() {
      originalAdapter = DioClient().dio.httpClientAdapter;
    });

    tearDown(() {
      DioClient().dio.httpClientAdapter = originalAdapter;
      DioClient().setAuthToken(null);
    });

    test('Google OAuth routes strictly by server role & handles 403 on switch-role cleanly', () async {
      final testDb = AppDatabase(NativeDatabase.memory());
      addTearDown(testDb.close);

      DioClient().dio.httpClientAdapter = _StubHttpAdapter((options) {
        if (options.path.endsWith('/auth/google')) {
          return _jsonResponse({
            'access_token': 'jwt_google_customer',
            'user_id': '650123456789012345678901',
            'name': 'Ritesh',
            'email': 'ritesh@example.com',
            'role': 'CUSTOMER',
          }, 200);
        }
        if (options.path.endsWith('/auth/switch-role')) {
          return _jsonResponse({
            'error': 'account is not authorized for Courier Partner mode',
          }, 403);
        }
        return _jsonResponse({'orders': []}, 200);
      });

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(testDb),
      ]);
      addTearDown(container.dispose);

      final ok = await container
          .read(authProvider.notifier)
          .exchangeGoogleIdToken('valid-google-id-token');
      expect(ok, isTrue);
      expect(container.read(authProvider).role, AppRole.customer);
      expect(container.read(roleProvider), AppRole.customer);
      expect(DioClient().authToken, 'jwt_google_customer');

      final switched = await container.read(authProvider.notifier).switchRole(AppRole.courier);
      expect(switched, isFalse);
      expect(container.read(authProvider).canSwitchToCourier, isFalse);
      expect(container.read(authProvider).role, AppRole.customer);
    });

    test('Multi-parcel active-job parser handles up to 5 batched parcels with OTPs omitted', () {
      final responsePayload = {
        'status': 'active_job_found',
        'orders': List.generate(5, (i) => {
          'id': 'order_batch_$i',
          'status': i == 0 ? 'PICKED_UP' : 'ASSIGNED',
          'package_type': '2-Wheeler',
          'pickup_address': 'Pickup $i',
          'dropoff_address': 'Dropoff $i',
          'courier_payout': 120.0 + i,
        }),
      };

      final parsed = parseActiveJobsResponse(responsePayload);
      expect(parsed.length, 5);
      expect(parsed.first['id'], 'order_batch_0');
      expect(parsed.last['id'], 'order_batch_4');
      for (final job in parsed) {
        expect(job.containsKey('pickup_otp'), isFalse);
        expect(job.containsKey('dropoff_otp'), isFalse);
      }
    });

    test('402 Payment Required flow tops up via PaymentService and retries POST /orders with same quote_id', () async {
      int orderAttempts = 0;
      String? firstQuoteId;
      String? retryQuoteId;

      final testDio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
      testDio.httpClientAdapter = _StubHttpAdapter((options) {
        if (options.path.endsWith('/orders')) {
          orderAttempts++;
          final body = options.data as Map;
          if (orderAttempts == 1) {
            firstQuoteId = body['quote_id'] as String?;
            return _jsonResponse({
              'error': 'insufficient_balance',
              'shortfall_inr': 150.0,
              'required_inr': 200.0,
              'current_inr': 50.0,
            }, 402);
          }
          retryQuoteId = body['quote_id'] as String?;
          return _jsonResponse({
            'order': {'id': 'order_retry_ok'},
            'notified_couriers': 2,
          }, 201);
        }
        if (options.path.endsWith('/payments/create-order')) {
          return _jsonResponse({
            'razorpay_order_id': 'order_rzp_123',
            'amount_paise': 15000,
          }, 200);
        }
        if (options.path.endsWith('/payments/verify')) {
          return _jsonResponse({
            'status': 'payment_verified_and_credited',
            'wallet_balance_paise': 20000,
          }, 200);
        }
        return _jsonResponse({}, 404);
      });

      const quoteId = 'quote_same_id_123';
      try {
        await testDio.post('/orders', data: {'quote_id': quoteId});
        fail('Expected 402 DioException on first order attempt');
      } on DioException catch (e) {
        expect(e.response?.statusCode, 402);
        final paymentResult = await PaymentService(dio: testDio).start3StepWalletTopUp(
          amountInr: 150.0,
          userPhone: '',
          userEmail: 'customer@example.com',
        );
        expect(paymentResult.isSuccess, isTrue);
        expect(paymentResult.newBalancePaise, 20000);

        final retryRes = await testDio.post('/orders', data: {'quote_id': quoteId});
        expect(retryRes.statusCode, 201);
        expect(firstQuoteId, quoteId);
        expect(retryQuoteId, quoteId);
      }
    });

    test('Logout clears Drift CachedOrders and SyncOutbox plus auth token', () async {
      final testDb = AppDatabase(NativeDatabase.memory());
      addTearDown(testDb.close);

      await testDb.into(testDb.cachedOrders).insert(
        CachedOrdersCompanion.insert(
          id: 'ord_1',
          status: 'ASSIGNED',
          payloadJson: '{"pickup_otp":"123456"}',
          updatedAt: DateTime.now(),
        ),
      );
      await testDb.queueEvent(
        eventId: 'evt_1',
        deliveryId: 'ord_1',
        eventType: 'PICKED_UP',
        payloadJson: '{}',
        sequenceNumber: 1,
      );

      expect((await testDb.select(testDb.cachedOrders).get()).length, 1);
      expect((await testDb.getPendingEvents()).length, 1);

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(testDb),
      ]);
      addTearDown(container.dispose);

      DioClient().setAuthToken('jwt_before_logout');
      await container.read(authProvider.notifier).logout();

      expect((await testDb.select(testDb.cachedOrders).get()), isEmpty);
      expect((await testDb.getPendingEvents()), isEmpty);
      expect(DioClient().authToken, isNull);
      expect(container.read(authProvider).isAuthenticated, isFalse);
    });

    test('Login automatically triggers deliveriesProvider load & 401 expired token auto-clears session', () async {
      final testDb = AppDatabase(NativeDatabase.memory());
      addTearDown(testDb.close);

      int ordersFetchCount = 0;
      bool forceExpiredToken = false;

      DioClient().dio.httpClientAdapter = _StubHttpAdapter((options) {
        if (options.path.endsWith('/auth/login')) {
          return _jsonResponse({
            'access_token': 'jwt_pwd_courier',
            'user_id': '650123456789012345678902',
            'name': 'Courier Partner',
            'email': 'courier@swiftroute.app',
            'role': 'COURIER',
            'can_switch_to_courier': true,
          }, 200);
        }
        if (options.path.endsWith('/auth/switch-role')) {
          final requestedRole = (options.data as Map)['role'] as String;
          return _jsonResponse({
            'access_token': 'jwt_switched_$requestedRole',
            'user_id': '650123456789012345678902',
            'role': requestedRole,
            'can_switch_to_courier': true,
          }, 200);
        }
        if (options.path.endsWith('/orders')) {
          ordersFetchCount++;
          if (forceExpiredToken) {
            return _jsonResponse({
              'error': 'invalid or expired token: token is expired',
            }, 401);
          }
          return _jsonResponse({
            'orders': [
              {
                'id': '650123456789012345678999',
                'status': 'ASSIGNED',
                'pickup_address': 'Sector 62, Noida',
                'dropoff_address': 'Connaught Place, New Delhi',
                'fare_paise': 18500,
                'distance_km': 19.4,
                'package_type': '2-Wheeler',
              }
            ],
          }, 200);
        }
        return _jsonResponse({}, 200);
      });

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(testDb),
      ]);
      addTearDown(container.dispose);

      // Before login: deliveriesProvider must NOT call /orders unauthenticated
      expect(container.read(deliveriesProvider).orders, isEmpty);
      expect(ordersFetchCount, 0);

      // Login as COURIER -> must set token, role, and allow switching to CUSTOMER and back
      final loggedIn = await container
          .read(authProvider.notifier)
          .login('courier@swiftroute.app', 'Secret123!', AppRole.courier);
      expect(loggedIn, isTrue);
      expect(container.read(authProvider).role, AppRole.courier);
      expect(container.read(authProvider).canSwitchToCourier, isTrue);

      // Switch COURIER -> CUSTOMER -> must retain canSwitchToCourier == true
      final switchedToCust = await container.read(authProvider.notifier).switchRole(AppRole.customer);
      expect(switchedToCust, isTrue);
      expect(container.read(authProvider).role, AppRole.customer);
      expect(container.read(authProvider).canSwitchToCourier, isTrue);

      // Watching deliveriesProvider after login automatically fetches live orders
      container.read(deliveriesProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(ordersFetchCount, greaterThanOrEqualTo(1));
      expect(container.read(deliveriesProvider).orders.length, 1);

      // Simulate expired JWT on protected /orders call -> auto-clears dead session cleanly
      forceExpiredToken = true;
      await container.read(deliveriesProvider.notifier).fetchOrders();
      expect(container.read(authProvider).isAuthenticated, isFalse);
      expect(DioClient().authToken, isNull);
    });
  });
}
