import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/account.dart';
import '../../core/router/app_router.dart';
import '../../core/session.dart';
import '../../core/storage/local_cache.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import 'legal.dart';
import '../../core/widgets/key_tap.dart';

/// The Terms changed since the person last agreed (`policyUpdate`).
class PolicyUpdate extends Notifier<bool> {
  bool _answered = false;

  @override
  bool build() => ref.read(prefsBoxProvider).get(AppSession.policyKey) == '1';

  /// The database says they haven't agreed to the current Terms.
  void show() {
    if (!_answered && !state) state = true;
  }

  /// Agreed (or chose to leave): saved with the account when signed in.
  void done({bool agreed = true}) {
    _answered = true;
    ref.read(prefsBoxProvider).delete(AppSession.policyKey);
    state = false;
    final person = ref.read(signedInPersonProvider);
    if (agreed && person != null) {
      ref
          .read(accountRepositoryProvider)
          .agreeToTerms(person)
          .catchError((Object _) {});
    }
  }
}

final policyUpdateProvider = NotifierProvider<PolicyUpdate, bool>(
  PolicyUpdate.new,
);

/// "We've updated our Terms" over the app until they agree (`I_`).
class PolicyUpdateOverlay extends ConsumerStatefulWidget {
  const PolicyUpdateOverlay({required this.onYourData, super.key});

  /// Opens Your data ("I don't agree: download or delete my data").
  final VoidCallback onYourData;

  @override
  ConsumerState<PolicyUpdateOverlay> createState() => _OverlayState();
}

class _OverlayState extends ConsumerState<PolicyUpdateOverlay> {
  /// The Terms are open over the app, so this steps aside until closed.
  bool _reading = false;

  Future<void> _read() async {
    setState(() => _reading = true);
    await showAppSheet<void>(
      rootNavigatorKey.currentContext ?? context,
      title: '',
      tall: true,
      builder: (_) => const LegalDocBody(LegalDoc.privacy),
    );
    if (mounted) setState(() => _reading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(policyUpdateProvider) || _reading) {
      return const SizedBox.shrink();
    }
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: const Color(0x73000000),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 24, 24, 36 + pad.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  "We've updated our Privacy Policy",
                  style: TextStyle(
                    fontSize: 28,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Text('What changed, in short:', style: AppText.meta),
                const SizedBox(height: 10),
                for (final (i, line) in const [
                  'Messages now open on every phone you sign in to, with nothing to approve',
                  'Messages are encrypted when they travel and when they are stored, and only the people in a chat can read it in the app',
                ].indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 8, left: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '•  ',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.text2,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            line,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.4,
                              color: AppColors.text2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: TapDetector(
                      onTap: _read,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'Read the Privacy Policy',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                AppButton(
                  'Agree and continue',
                  size: ButtonSize.l,
                  expand: true,
                  onTap: () {
                    ref.read(policyUpdateProvider.notifier).done();
                    AppSession.say(
                      'Thanks. Your agreement is saved in Settings → Your data.',
                    );
                  },
                ),
                const SizedBox(height: 10),
                Center(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: TapDetector(
                      onTap: () {
                        ref
                            .read(policyUpdateProvider.notifier)
                            .done(agreed: false);
                        widget.onYourData();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          "I don't agree: download or delete my data",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: AppColors.text2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
