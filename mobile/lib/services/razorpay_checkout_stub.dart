import 'razorpay_checkout.dart';

/// Non-web stub. Native Android/iOS live checkout requires integrating `razorpay_flutter`.
Future<RazorpayCheckoutResponse?> openRazorpayCheckout({
  required String keyId,
  required String orderId,
  required int amountPaise,
  required String userEmail,
  required String userPhone,
}) async {
  throw UnsupportedError(
    'Live Razorpay checkout is active on Web; native Android/iOS requires razorpay_flutter SDK.',
  );
}
