import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/e2e/contacts.dart';
import '../../data/e2e/keys.dart';

/// "Encryption" for a chat with one person: the security code both phones
/// should show. Matching codes mean no one is in the middle.
Future<void> showSecurityCodeSheet(
  BuildContext context, {
  required String personId,
  required String name,
}) {
  ContactKeys.acknowledge(personId);
  return showAppSheet<void>(
    context,
    title: 'Encryption',
    builder: (sheet) => _SecurityCode(personId: personId, name: name),
  );
}

class _SecurityCode extends StatefulWidget {
  const _SecurityCode({required this.personId, required this.name});

  final String personId;
  final String name;

  @override
  State<_SecurityCode> createState() => _SecurityCodeState();
}

class _SecurityCodeState extends State<_SecurityCode> {
  late final Future<(String, List<String>)?> _code = _load();

  Future<(String, List<String>)?> _load() async {
    final theirs = await MessageKeys.publicKeyFor(widget.personId);
    final mine = await MessageKeys.myPublicKey();
    final me = MessageKeys.personId;
    if (theirs == null || mine == null || me == null) return null;
    ContactKeys.note(widget.personId, theirs);
    ContactKeys.acknowledge(widget.personId);
    return (
      theirs,
      await ContactKeys.securityCode(me, mine, widget.personId, theirs),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.name.split(' ').first;
    return FutureBuilder(
      future: _code,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator.adaptive()),
          );
        }
        final data = snap.data;
        if (data == null) {
          return Text(
            "$first hasn't opened Art and Artist since messages became end-to-end encrypted, so there's no code to compare yet.",
            style: AppText.body,
          );
        }
        final (theirKey, code) = data;
        final verified = ContactKeys.verified(widget.personId, theirKey);
        return StatefulBuilder(
          builder: (context, setLocal) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Messages with $first are end-to-end encrypted. To be sure no one is in the middle, compare this code with the one on $first’s phone, in person or on a call.',
                style: AppText.body,
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.fill,
                  borderRadius: BorderRadius.circular(AppRadii.l),
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 18,
                  runSpacing: 12,
                  children: [
                    for (final group in code)
                      Text(
                        group,
                        style: const TextStyle(
                          fontSize: 20,
                          letterSpacing: 2,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (verified)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.shieldCheck,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 6),
                    Text('You verified $first', style: AppText.body),
                  ],
                )
              else
                AppButton(
                  'The codes match',
                  size: ButtonSize.l,
                  variant: ButtonVariant.secondary,
                  onTap: () {
                    ContactKeys.markVerified(widget.personId, theirKey);
                    setLocal(() {});
                    showToast(context, 'Marked $first as verified');
                  },
                ),
              const SizedBox(height: 10),
              Text(
                "If they don't match, don't share anything sensitive and tell $first. The code changes when either of you gets a new phone without restoring a backup.",
                style: AppText.meta,
              ),
            ],
          ),
        );
      },
    );
  }
}
