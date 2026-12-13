import '../../data/e2e/keys.dart';
import '../../data/push.dart';
import 'package:clerk_flutter/clerk_flutter.dart' show ClerkAuth;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/account.dart';
import '../../core/auth/clerk_session.dart';
import '../../core/config/env.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../entry/entry_state.dart';
import 'account_live.dart';
import 'legal.dart';

/// Contact details, sign-in methods and devices on this account. Held on
/// the device until the account service is connected.
class AccountState {
  const AccountState({
    this.phone = '+91 98••• ••210',
    this.email = 'kiran@••••.in',
    this.signIn = const {'Apple', 'Google', 'Email'},
    this.othersSignedOut = false,
  });

  final String phone;
  final String email;
  final Set<String> signIn;

  /// "Sign out of all other devices" was used.
  final bool othersSignedOut;

  AccountState copyWith({
    String? phone,
    String? email,
    Set<String>? signIn,
    bool? othersSignedOut,
  }) => AccountState(
    phone: phone ?? this.phone,
    email: email ?? this.email,
    signIn: signIn ?? this.signIn,
    othersSignedOut: othersSignedOut ?? this.othersSignedOut,
  );
}

class AccountNotifier extends Notifier<AccountState> {
  @override
  AccountState build() => const AccountState();
  void set(AccountState a) => state = a;
}

final accountProvider = NotifierProvider<AccountNotifier, AccountState>(
  AccountNotifier.new,
);

const signInMethods = ['Apple', 'Google', 'Email'];

/// "+91 98••• ••210", "kiran@••••.in" (`Q7`).
String maskContact(bool phone, String v) {
  if (phone) {
    final d = v.replaceAll(RegExp(r'\D'), '');
    final n = d.length > 10 ? d.substring(d.length - 10) : d;
    return n.length < 10
        ? v
        : '+91 ${n.substring(0, 2)}••• ••${n.substring(7)}';
  }
  final at = v.indexOf('@');
  if (at < 0) return v;
  final dot = v.lastIndexOf('.');
  return '${v.substring(0, at)}@••••${dot > at ? v.substring(dot) : ''}';
}

/// "Change phone number" / "Change email": new value, then a code (`nb`).
Future<void> showChangeContactSheet(
  BuildContext context, {
  required bool phone,
}) => showAppSheet<void>(
  context,
  title: phone ? 'Change phone number' : 'Change email',
  builder: (_) => _ChangeContact(phone: phone, outer: context),
);

class _ChangeContact extends ConsumerStatefulWidget {
  const _ChangeContact({required this.phone, required this.outer});

  final bool phone;
  final BuildContext outer;

  @override
  ConsumerState<_ChangeContact> createState() => _ChangeContactState();
}

class _ChangeContactState extends ConsumerState<_ChangeContact> {
  final _value = TextEditingController();
  final _code = TextEditingController();
  bool _tried = false;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _value.addListener(() => setState(() {}));
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _value.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _valid => widget.phone
      ? RegExp(r'^\+?[\d\s-]{10,15}$').hasMatch(_value.text.trim())
      : RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_value.text.trim());

  @override
  Widget build(BuildContext context) {
    final what = widget.phone ? 'phone number' : 'email address';
    if (!_sent) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel('New $what'),
          AppField(
            controller: _value,
            keyboardType: widget.phone
                ? TextInputType.phone
                : TextInputType.emailAddress,
            hint: widget.phone ? '+91 98765 43210' : 'you@example.com',
            errorText: _tried && !_valid ? 'Enter a valid $what.' : null,
          ),
          const SizedBox(height: 10),
          Text(
            widget.phone
                ? "We'll text a 6-digit code to the new number. Projects waiting on your old number aren't moved automatically."
                : "We'll email a 6-digit code to the new address. You'll sign in with it from then on.",
            style: AppText.meta,
          ),
          const SizedBox(height: 16),
          AppButton(
            'Send code',
            size: ButtonSize.l,
            onTap: () => setState(() {
              _tried = true;
              if (_valid) _sent = true;
            }),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel('Code sent to ${_value.text.trim()}'),
        AppField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          hint: '••••••',
        ),
        const SizedBox(height: 8),
        Text('This is a test version: any 6 digits work.', style: AppText.meta),
        const SizedBox(height: 16),
        AppButton(
          'Confirm',
          size: ButtonSize.l,
          onTap: _code.text.length == 6
              ? () {
                  final a = ref.read(accountProvider);
                  final v = maskContact(widget.phone, _value.text.trim());
                  ref
                      .read(accountProvider.notifier)
                      .set(
                        widget.phone
                            ? a.copyWith(phone: v)
                            : a.copyWith(email: v),
                      );
                  Navigator.pop(context);
                  showToast(
                    widget.outer,
                    widget.phone ? 'Phone number updated' : 'Email updated',
                  );
                }
              : null,
        ),
        AppButton(
          'Use a different $what',
          variant: ButtonVariant.plain,
          onTap: () => setState(() {
            _sent = false;
            _code.clear();
          }),
        ),
      ],
    );
  }
}

/// Connect or remove a way to sign in; the last one can't go.
void showSignInSheet(BuildContext context, WidgetRef ref, String method) {
  final a = ref.read(accountProvider);
  final connected = a.signIn.contains(method);
  showAppSheet<void>(
    context,
    title: connected ? method : 'Connect $method',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: connected
          ? [
              Text('You can sign in with $method.', style: AppText.meta),
              const SizedBox(height: 16),
              if (a.signIn.length > 1)
                AppButton(
                  'Remove $method',
                  size: ButtonSize.l,
                  variant: ButtonVariant.outline,
                  onTap: () {
                    ref
                        .read(accountProvider.notifier)
                        .set(a.copyWith(signIn: {...a.signIn}..remove(method)));
                    Navigator.pop(sheet);
                    showToast(context, '$method removed');
                  },
                )
              else
                Text(
                  "This is your only way to sign in, so it can't be removed. Connect another one first.",
                  style: AppText.meta,
                ),
            ]
          : [
              Text(
                "Sign in with $method once to connect it to this account. You'll be able to use either from then on.",
                style: AppText.meta,
              ),
              const SizedBox(height: 16),
              AppButton(
                'Continue with $method',
                size: ButtonSize.l,
                onTap: () {
                  ref
                      .read(accountProvider.notifier)
                      .set(a.copyWith(signIn: {...a.signIn, method}));
                  Navigator.pop(sheet);
                  showToast(context, '$method connected');
                },
              ),
              const SizedBox(height: 8),
              Text(
                'This is a test version: the provider is simulated.',
                style: AppText.meta,
              ),
            ],
    ),
  );
}

/// This phone and any others signed in, with sign-out.
void showDevicesSheet(
  BuildContext context,
  WidgetRef ref,
) => showAppSheet<void>(
  context,
  title: 'Signed-in devices',
  builder: (sheet) => Consumer(
    builder: (context, ref, _) {
      final a = ref.watch(accountProvider);
      void signOutOthers(String toast) {
        ref
            .read(accountProvider.notifier)
            .set(a.copyWith(othersSignedOut: true));
        showToast(context, toast);
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Group(
            children: [
              const GroupRow(
                label: 'This phone · this device',
                detail: 'Hyderabad · Active now',
                chevron: false,
              ),
              if (!a.othersSignedOut)
                GroupRow(
                  label: 'iPad',
                  detail: 'Hyderabad · 3 days ago',
                  chevron: false,
                  trailing: AppButton(
                    'Sign out',
                    size: ButtonSize.s,
                    variant: ButtonVariant.outline,
                    onTap: () => signOutOthers('Signed out of iPad'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (a.othersSignedOut)
            Text('Only this device is signed in.', style: AppText.meta)
          else
            AppButton(
              'Sign out of all other devices',
              variant: ButtonVariant.outline,
              onTap: () => signOutOthers('Signed out of all other devices'),
            ),
          const SizedBox(height: 10),
          Text(
            "Don't recognise a device? Sign it out, then change your password for that sign-in method.",
            style: AppText.meta,
          ),
        ],
      );
    },
  ),
);

/// "Report a problem" with the app (`X7`).
void showProblemSheet(BuildContext context) {
  final text = TextEditingController();
  showAppSheet<void>(
    context,
    title: 'Report a problem',
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('What went wrong?'),
          AppField(
            controller: text,
            maxLines: 6,
            minLines: 4,
            hint: 'What you were doing, and what happened',
            onChanged: (_) => set(() {}),
          ),
          const SizedBox(height: 10),
          Text(
            'We include your app version and device. To report a person or post, use Report on it instead.',
            style: AppText.meta,
          ),
          const SizedBox(height: 16),
          AppButton(
            'Send',
            size: ButtonSize.l,
            onTap: text.text.trim().isEmpty
                ? null
                : () {
                    Navigator.pop(sheet);
                    showToast(
                      context,
                      "Sent. We'll reply by email within 2 working days.",
                    );
                  },
          ),
        ],
      ),
    ),
  );
}

/// What you've agreed to, download, and deleting the account (`yourData`).
class YourDataPage extends ConsumerStatefulWidget {
  const YourDataPage({this.startAtDelete = false, super.key});

  final bool startAtDelete;

  @override
  ConsumerState<YourDataPage> createState() => _YourDataPageState();
}

class _YourDataPageState extends ConsumerState<YourDataPage> {
  late String _step = widget.startAtDelete ? 'delete' : 'home';
  final _confirm = TextEditingController();

  @override
  void initState() {
    super.initState();
    _confirm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  void _back() {
    if (_step == 'home' || (widget.startAtDelete && _step == 'delete')) {
      Navigator.pop(context);
    } else {
      setState(() => _step = _step == 'confirm' ? 'delete' : 'home');
    }
  }

  /// Signed in, a file of everything opens in the browser to save.
  Future<void> _download() async {
    if (Env.clerkConfigured) return downloadData(context);
    showToast(context, 'This is a test version: there is no data to download.');
  }

  /// "Version 1.1 · Agreed 18 Oct" from what was saved.
  Widget _agreement(String label, String document, LegalDoc doc) {
    final agreements = Env.clerkConfigured
        ? ref.watch(agreementsProvider).value
        : null;
    final agreed = agreements == null ? null : agreements[document];
    return GroupRow(
      label: label,
      detail: agreed == null
          ? (Env.clerkConfigured ? null : 'Version 1 · Agreed when you joined')
          : 'Version ${agreed.version}'
                '${agreed.version == legalVersion ? '' : ' · a newer version is out'}',
      value: agreed == null
          ? (Env.clerkConfigured ? null : '18 Oct')
          : shortDate(agreed.at),
      onTap: () => openLegal(context, doc),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget bullets(String title, List<String> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(fontSize: 14, color: AppColors.text2)),
        const SizedBox(height: 6),
        for (final i in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '•  $i',
              style: const TextStyle(fontSize: 16, height: 1.4),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );

    final body = switch (_step) {
      'delete' => [
        const LargeTitle('Delete your account'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                "Your account is deactivated first. Sign in within 30 days and everything comes back. After that it's deleted.",
                style: TextStyle(fontSize: 17, height: 1.45),
              ),
              const SizedBox(height: 18),
              bullets('Deleted', const [
                'Your profile, photo, portfolio and posts',
                "Follows, saved roles and interest you've sent",
                "Projects you've been privately added to, and credits you haven't accepted",
              ]),
              bullets("Kept, because they're other people's records too", const [
                "Credits you've accepted stay on those films under your name, with no link to a profile",
                'Messages stay with the people you wrote to, shown as "Deleted account"',
                "Reports stay with Art and Artist's safety team for a limited time",
              ]),
              AppButton(
                'Download my data first',
                size: ButtonSize.l,
                variant: ButtonVariant.secondary,
                onTap: _download,
              ),
              const SizedBox(height: 10),
              AppButton(
                'Continue',
                size: ButtonSize.l,
                onTap: () => setState(() => _step = 'confirm'),
              ),
            ],
          ),
        ),
      ],
      'confirm' => [
        const LargeTitle('Are you sure?'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Type DELETE to deactivate your account now. It's permanently deleted after 30 days.",
                style: AppText.meta,
              ),
              const SizedBox(height: 12),
              AppField(
                controller: _confirm,
                textCapitalization: TextCapitalization.characters,
              ),
              const SizedBox(height: 16),
              AppButton(
                'Deactivate and delete',
                size: ButtonSize.l,
                variant: ButtonVariant.danger,
                onTap: _confirm.text.trim().toUpperCase() != 'DELETE'
                    ? null
                    : () async {
                        final clerk = Env.clerkConfigured
                            ? ClerkAuth.of(context, listen: false)
                            : null;
                        if (clerk != null) {
                          try {
                            await ref
                                .read(accountRepositoryProvider)
                                .requestDeletion();
                          } catch (_) {
                            if (context.mounted) {
                              showToast(
                                context,
                                "Couldn't delete your account. Check your connection and try again.",
                              );
                            }
                            return;
                          }
                        }
                        if (!context.mounted) return;
                        final onboarded = ref.read(onboardedProvider.notifier);
                        final router = GoRouter.of(context);
                        // Signed out before the app starts afresh: starting
                        // afresh while still signed in counts as signing in
                        // again, which restores the account.
                        await Push.forget();
                        if (clerk != null) {
                          try {
                            await ClerkSession.signOut(clerk);
                          } catch (_) {
                            AppSession.say(
                              "Your account is deactivated, but signing out didn't finish. Sign out from Settings.",
                            );
                            return;
                          }
                        }
                        MessageKeys.signOut();
                        // Back to the welcome screen.
                        onboarded.reset();
                        router.go('/home');
                        AppSession.say(
                          'Your account is deactivated and will be deleted in 30 days. Sign in before then to restore it.',
                        );
                      },
              ),
            ],
          ),
        ),
      ],
      _ => [
        const LargeTitle('Your data'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Group(
                title: "What you've agreed to",
                children: [
                  _agreement('Terms of Service', 'terms', LegalDoc.terms),
                  _agreement('Privacy Policy', 'privacy', LegalDoc.privacy),
                  _agreement(
                    'Community guidelines',
                    'guidelines',
                    LegalDoc.guidelines,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Group(
                title: 'Your information',
                children: [
                  GroupRow(label: 'Download your data', onTap: _download),
                  GroupRow(
                    label: 'Delete account',
                    danger: true,
                    chevron: false,
                    onTap: () => setState(() => _step = 'delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    };

    return PopScope(
      canPop: _step == 'home' || (widget.startAtDelete && _step == 'delete'),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: PageScaffold(
        body: ListView(
          padding: EdgeInsets.only(
            bottom: 32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: body,
        ),
      ),
    );
  }
}
