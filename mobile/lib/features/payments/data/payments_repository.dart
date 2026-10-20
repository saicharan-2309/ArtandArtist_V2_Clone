import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

class RazorpayOrder {
  const RazorpayOrder({
    required this.orderId,
    required this.amountPaise,
    required this.currency,
    required this.keyId,
  });

  factory RazorpayOrder.fromJson(Map<String, dynamic> json) => RazorpayOrder(
    orderId: json['order_id'] as String,
    amountPaise: json['amount_paise'] as int,
    currency: json['currency'] as String,
    keyId: json['key_id'] as String,
  );

  final String orderId;
  final int amountPaise;
  final String currency;
  final String keyId;
}

class PaymentsRepository {
  PaymentsRepository(this._api);

  final Dio _api;

  Future<RazorpayOrder> createOrder({
    required int amountPaise,
    required String purpose,
    String? artistId,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/v1/payments/orders',
      data: {
        'amount_paise': amountPaise,
        'purpose': purpose,
        'artist_id': ?artistId,
      },
    );
    return RazorpayOrder.fromJson(res.data!);
  }

  Future<void> verify({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    await _api.post<void>(
      '/api/v1/payments/verify',
      data: {
        'razorpay_order_id': orderId,
        'razorpay_payment_id': paymentId,
        'razorpay_signature': signature,
      },
    );
  }
}

final paymentsRepositoryProvider = Provider<PaymentsRepository>(
  (ref) => PaymentsRepository(ref.watch(dioProvider)),
);
