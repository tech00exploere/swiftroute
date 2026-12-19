import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../core/network/dio_client.dart';
import 'razorpay_checkout.dart';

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

  String _extractError(Object e) {
    if (e is DioException && e.response?.data is Map) {
      final serverMsg = e.response?.data['error'] as String?;
      if (serverMsg != null && serverMsg.isNotEmpty) return serverMsg;
    }
    if (e is UnsupportedError && e.message != null) return e.message!;
    return 'Payment could not be completed. Please try again.';
  }

  Future<PaymentResult> start3StepWalletTopUp({
    required double amountInr,
    required String userPhone,
    required String userEmail,
  }) async {
    if (amountInr < 1.0) {
      return PaymentResult(isSuccess: false, error: 'Minimum top-up amount is ₹1.00 (100 paise).');
    }

    try {
      // Create server-persisted Razorpay order
      final orderRes = await _dio.post('/payments/create-order', data: {
        'amount_inr': amountInr,
        'receipt': 'rcpt_${DateTime.now().millisecondsSinceEpoch}',
        'client_platform': kIsWeb ? 'web' : 'mobile_native',
      });

      if (orderRes.statusCode != 200 || orderRes.data['razorpay_order_id'] == null) {
        return PaymentResult(isSuccess: false, error: 'Failed to create payment order on gateway.');
      }

      final rzpOrderId = orderRes.data['razorpay_order_id'] as String;
      final mode = (orderRes.data['mode'] as String?) ?? 'sandbox';
      final keyId = (orderRes.data['key_id'] as String?) ?? razorpayKeyId;
      final amountPaise = (orderRes.data['amount_paise'] as num?)?.toInt() ?? (amountInr * 100).round();

      String paymentId;
      String signature = '';
      String verifiedOrderId = rzpOrderId;

      if (mode == 'live') {
        final checkoutRes = await openRazorpayCheckout(
          keyId: keyId,
          orderId: rzpOrderId,
          amountPaise: amountPaise,
          userEmail: userEmail,
          userPhone: userPhone,
        );
        if (checkoutRes == null) {
          return PaymentResult(isSuccess: false, error: 'Payment cancelled.');
        }
        paymentId = checkoutRes.paymentId;
        verifiedOrderId = checkoutRes.orderId;
        signature = checkoutRes.signature;
      } else {
        paymentId = 'pay_${DateTime.now().millisecondsSinceEpoch}';
      }

      // Verify payment order & atomically credit MongoDB wallet
      final verifyRes = await _dio.post('/payments/verify', data: {
        'razorpay_order_id': verifiedOrderId,
        'razorpay_payment_id': paymentId,
        if (signature.isNotEmpty) 'razorpay_signature': signature,
        'amount_inr': amountInr,
      });

      if (verifyRes.statusCode == 200 && verifyRes.data['wallet_balance_paise'] != null) {
        final newBal = (verifyRes.data['wallet_balance_paise'] as num).toInt();
        return PaymentResult(
          isSuccess: true,
          paymentId: paymentId,
          orderId: verifiedOrderId,
          newBalancePaise: newBal,
        );
      } else {
        return PaymentResult(isSuccess: false, error: 'Payment signature verification failed.');
      }
    } catch (e) {
      debugPrint('Error in Payment Gateway Flow: $e');
      return PaymentResult(isSuccess: false, error: _extractError(e));
    }
  }
}
