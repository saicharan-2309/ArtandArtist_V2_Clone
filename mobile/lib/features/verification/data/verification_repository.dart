import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

class VerificationRepository {
  VerificationRepository(this._api);

  final Dio _api;

  /// The backend builds the DigiLocker OAuth URL (PKCE + state); after consent
  /// DigiLocker redirects to the backend, which deep-links back into the app.
  Future<Uri> digilockerAuthorizeUrl() async {
    final res = await _api.get<Map<String, dynamic>>(
      '/api/v1/verification/digilocker/authorize',
    );
    return Uri.parse(res.data!['authorize_url'] as String);
  }
}

final verificationRepositoryProvider = Provider<VerificationRepository>(
  (ref) => VerificationRepository(ref.watch(dioProvider)),
);
