import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

import 'payments_repository.dart';

class PaymentFailedException implements Exception {
  const PaymentFailedException(this.code, this.message);

  final int? code;
  final String? message;

  @override
  String toString() => 'PaymentFailedException($code, $message)';
}

/// Wraps the callback-based Razorpay SDK in a Future.
class RazorpayCheckout {
  final Razorpay _razorpay = Razorpay();

  Future<PaymentSuccessResponse> open(
    RazorpayOrder order, {
    required String name,
    String? description,
    String? email,
    String? contact,
  }) {
    final completer = Completer<PaymentSuccessResponse>();
    _razorpay
      ..clear()
      ..on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
        if (!completer.isCompleted) completer.complete(r);
      })
      ..on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
        if (!completer.isCompleted) {
          completer.completeError(PaymentFailedException(r.code, r.message));
        }
      });
    _razorpay.open({
      'key': order.keyId,
      'order_id': order.orderId,
      'amount': order.amountPaise,
      'currency': order.currency,
      'name': name,
      'description': ?description,
      'prefill': {'email': ?email, 'contact': ?contact},
    });
    return completer.future;
  }

  void dispose() => _razorpay.clear();
}
