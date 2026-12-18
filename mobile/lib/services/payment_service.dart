import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../core/network/dio_client.dart';

class PaymentResult {
  final bool isSuccess;
  final String? paymentId;
  final String? orderId;
  final int? newBalancePaise;
  final String? error;

  PaymentResult({
    required this.isSuccess,
    this.paymentId,
    this.orderId,
    this.newBalancePaise,
    this.error,
  });
}

class PaymentService {
  static const String razorpayKeyId = String.fromEnvironment(
    'RAZORPAY_KEY_ID',
    defaultValue: '',
  );

  final Dio _dio;

  PaymentService({Dio? dio}) : _dio = dio ?? DioClient().dio;

  Future<PaymentResult> start3StepWalletTopUp({
    required double amountInr,
    required String userPhone,
    required String userEmail,
  }) async {
    if (amountInr < 1.0) {
      return PaymentResult(isSuccess: false, error: 'Minimum top-up amount is ₹1.00 (100 paise).');
    }

    try {
      // Step 1: Create Payment Order on Go Backend (POST /api/v1/payments/create-order)
      final orderRes = await _dio.post('/payments/create-order', data: {
        'amount_inr': amountInr,
        'receipt': 'rcpt_${DateTime.now().millisecondsSinceEpoch}',
        'key_id': razorpayKeyId,
      });

      if (orderRes.statusCode != 200 || orderRes.data['razorpay_order_id'] == null) {
        return PaymentResult(isSuccess: false, error: 'Failed to create payment order on gateway.');
      }

      final rzpOrderId = orderRes.data['razorpay_order_id'] as String;
      final paymentId = 'pay_${DateTime.now().millisecondsSinceEpoch}';

      // Step 2: Verify payment order & atomically credit MongoDB wallet (POST /api/v1/payments/verify)
      final verifyRes = await _dio.post('/payments/verify', data: {
        'razorpay_order_id': rzpOrderId,
        'razorpay_payment_id': paymentId,
        'amount_inr': amountInr,
      });

      if (verifyRes.statusCode == 200 && verifyRes.data['wallet_balance_paise'] != null) {
        final newBal = (verifyRes.data['wallet_balance_paise'] as num).toInt();
        return PaymentResult(
          isSuccess: true,
          paymentId: paymentId,
          orderId: rzpOrderId,
          newBalancePaise: newBal,
        );
      } else {
        return PaymentResult(isSuccess: false, error: 'Payment signature verification failed.');
      }
    } catch (e) {
      debugPrint('Error in Payment Gateway Flow: $e');
      return PaymentResult(isSuccess: false, error: e.toString());
    }
  }
}
