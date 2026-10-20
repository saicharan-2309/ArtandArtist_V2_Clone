import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/payments_repository.dart';
import '../data/razorpay_checkout.dart';

/// create order (backend) -> Razorpay checkout -> verify signature (backend).
/// The backend treats the Razorpay webhook as the source of truth for capture.
class PaymentFlow {
  PaymentFlow(this._repository, this._checkout);

  final PaymentsRepository _repository;
  final RazorpayCheckout _checkout;

  Future<void> pay({
    required int amountPaise,
    required String purpose,
    required String merchantName,
    String? artistId,
    String? email,
  }) async {
    final order = await _repository.createOrder(
      amountPaise: amountPaise,
      purpose: purpose,
      artistId: artistId,
    );
    final result = await _checkout.open(
      order,
      name: merchantName,
      description: purpose,
      email: email,
    );
    await _repository.verify(
      orderId: result.orderId!,
      paymentId: result.paymentId!,
      signature: result.signature!,
    );
  }
}

final paymentFlowProvider = Provider.autoDispose<PaymentFlow>((ref) {
  final checkout = RazorpayCheckout();
  ref.onDispose(checkout.dispose);
  return PaymentFlow(ref.watch(paymentsRepositoryProvider), checkout);
});
