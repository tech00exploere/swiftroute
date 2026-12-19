import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'razorpay_checkout.dart';

/// Opens the Razorpay Standard Web Checkout modal (`checkout.js` loaded in web/index.html)
/// and resolves with the genuine `razorpay_payment_id`, `razorpay_order_id`, and `razorpay_signature`.
Future<RazorpayCheckoutResponse?> openRazorpayCheckout({
  required String keyId,
  required String orderId,
  required int amountPaise,
  required String userEmail,
  required String userPhone,
}) {
  final completer = Completer<RazorpayCheckoutResponse?>();

  final rzpCtor = globalContext.getProperty<JSAny?>('Razorpay'.toJS);
  if (rzpCtor == null || !rzpCtor.isA<JSFunction>()) {
    completer.completeError(
      StateError('Razorpay checkout.js failed to load. Check network access and refresh.'),
    );
    return completer.future;
  }

  final isTestKey = keyId.startsWith('rzp_test_');

  final prefill = JSObject();
  if (userEmail.isNotEmpty) prefill.setProperty('email'.toJS, userEmail.toJS);
  if (userPhone.isNotEmpty) prefill.setProperty('contact'.toJS, userPhone.toJS);
  if (isTestKey && userEmail.isNotEmpty && userPhone.isNotEmpty) {
    prefill.setProperty('method'.toJS, 'netbanking'.toJS);
  }

  final theme = JSObject();
  theme.setProperty('color'.toJS, '#F15A29'.toJS);

  final modal = JSObject();
  modal.setProperty(
    'ondismiss'.toJS,
    (() {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }).toJS,
  );

  final options = JSObject();
  options.setProperty('key'.toJS, keyId.toJS);
  options.setProperty('amount'.toJS, amountPaise.toJS);
  options.setProperty('currency'.toJS, 'INR'.toJS);
  options.setProperty('name'.toJS, 'SwiftRoute'.toJS);
  options.setProperty('description'.toJS, 'SwiftRoute Wallet Top-Up'.toJS);
  options.setProperty('order_id'.toJS, orderId.toJS);
  options.setProperty('prefill'.toJS, prefill);
  options.setProperty('theme'.toJS, theme);
  options.setProperty('modal'.toJS, modal);

  // Desktop UPI QR cannot be scanned by live UPI apps when using Razorpay Test Mode keys (`rzp_test_*`).
  // Hide UPI QR in test mode so Netbanking / Card / Wallet appear directly, allowing 1-click
  // completion via Razorpay's official Test Mode "Success" simulator with genuine HMAC verification.
  if (isTestKey) {
    final hideUpi = JSObject();
    hideUpi.setProperty('method'.toJS, 'upi'.toJS);

    final preferences = JSObject();
    preferences.setProperty('show_default_blocks'.toJS, true.toJS);

    final display = JSObject();
    display.setProperty('hide'.toJS, <JSObject>[hideUpi].toJS);
    display.setProperty('preferences'.toJS, preferences);

    final config = JSObject();
    config.setProperty('display'.toJS, display);
    options.setProperty('config'.toJS, config);
  }

  options.setProperty(
    'handler'.toJS,
    ((JSObject response) {
      if (completer.isCompleted) return;
      final paymentId = (response.getProperty<JSString?>('razorpay_payment_id'.toJS))?.toDart ?? '';
      final returnedOrderId = (response.getProperty<JSString?>('razorpay_order_id'.toJS))?.toDart ?? orderId;
      final signature = (response.getProperty<JSString?>('razorpay_signature'.toJS))?.toDart ?? '';
      completer.complete(
        RazorpayCheckoutResponse(
          paymentId: paymentId,
          orderId: returnedOrderId,
          signature: signature,
        ),
      );
    }).toJS,
  );

  final rzpInstance = (rzpCtor as JSFunction).callAsConstructor<JSObject>(options);
  rzpInstance.callMethod<JSAny?>(
    'on'.toJS,
    'payment.failed'.toJS,
    ((JSObject errObj) {
      if (completer.isCompleted) return;
      final errDetail = errObj.getProperty<JSObject?>('error'.toJS);
      final desc = errDetail?.getProperty<JSString?>('description'.toJS)?.toDart ?? 'Payment failed';
      completer.completeError(Exception(desc));
    }).toJS,
  );

  rzpInstance.callMethod<JSAny?>('open'.toJS);
  return completer.future;
}
