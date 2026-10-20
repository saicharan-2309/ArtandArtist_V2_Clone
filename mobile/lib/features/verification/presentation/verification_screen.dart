import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/verification_repository.dart';

class VerificationScreen extends ConsumerStatefulWidget {
  const VerificationScreen({super.key});

  @override
  ConsumerState<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends ConsumerState<VerificationScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _startDigiLocker() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final url = await ref
          .read(verificationRepositoryProvider)
          .digilockerAuthorizeUrl();
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      setState(() => _error = 'DigiLocker verification is not available yet.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify your profile')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Verified artists get a badge on their profile. We use DigiLocker '
              'to confirm your identity and only store your name and a '
              'reference id.',
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _loading ? null : _startDigiLocker,
              icon: const Icon(Icons.verified_user),
              label: Text(_loading ? 'Opening…' : 'Verify with DigiLocker'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
