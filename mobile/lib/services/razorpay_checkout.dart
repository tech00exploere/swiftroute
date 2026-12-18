export 'razorpay_checkout_stub.dart'
    if (dart.library.js_interop) 'razorpay_checkout_web.dart';

class RazorpayCheckoutResponse {
  final String paymentId;
  final String orderId;
  final String signature;

  const RazorpayCheckoutResponse({
    required this.paymentId,
    required this.orderId,
    required this.signature,
  });
}
