import 'package:clerk_auth/clerk_auth.dart'
    show
        ClerkError,
        Email,
        ExternalAccount,
        IdentifierType,
        Strategy,
        UserAttribute;
import 'package:clerk_flutter/clerk_flutter.dart' show ClerkAuthState;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/clerk_session.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/personal.dart';
import '../profile/edit_profile_screen.dart' show PhoneVerify;

// Settings → Account for a real sign-in: what Clerk and the database hold,
// and changes made through them. Sample mode keeps settings_account.dart.

/// The account function on the server (supabase/functions/account).
Future<dynamic> accountCall(
  String action, [
  Map<String, dynamic> more = const {},
]) async => (await Supabase.instance.client.functions.invoke(
  'account',
  body: {'action': action, ...more},
)).data;

/// Saves the email and phone just verified with Clerk to the database,
/// then reloads what the app shows.
Future<void> syncContact(WidgetRef ref) async {
  try {
    await accountCall('sync_contact');
    ref.invalidate(personalProvider);
  } catch (_) {
    // Also saved the next time they sign in.
  }
}

/// "Google" / "Apple" connected to the account.
ExternalAccount? connectedAccount(ClerkAuthState clerk, String method) => clerk
    .user
    ?.externalAccounts
    ?.where(
      (a) =>
          a.isVerified &&
          a.provider.toLowerCase().contains(method.toLowerCase()),
    )
    .firstOrNull;

String clerkMessage(Object e, String fallback) => e is ClerkError
    ? (e.errors?.errors?.firstOrNull?.fullMessage ?? fallback)
    : "Couldn't reach Art and Artist. Check your connection and try again.";

/// A phone signed in to the account.
class Device {
  const Device({
    required this.id,
    required this.lastActive,
    this.device,
    this.mobile,
    this.city,
    this.country,
  });

  factory Device.from(Map<String, dynamic> m) => Device(
    id: m['id'] as String,
    lastActive: DateTime.parse(m['last_active_at'] as String).toLocal(),
    device: m['device'] as String?,
    mobile: m['mobile'] as bool?,
    city: m['city'] as String?,
    country: m['country'] as String?,
  );

  final String id;
  final DateTime lastActive;
  final String? device;
  final bool? mobile;
  final String? city;
  final String? country;

  String get label => device ?? 'Art and Artist app';

  String get place => [?city, ?country].join(', ');
}

final devicesProvider = FutureProvider.autoDispose<List<Device>>((ref) async {
  final rows = await accountCall('devices') as List<dynamic>;
  return [for (final r in rows) Device.from((r as Map).cast())];
});

/// What the person agreed to, and when (the consents table).
final agreementsProvider =
    FutureProvider.autoDispose<Map<String, ({String version, DateTime at})>>((
      ref,
    ) async {
      final me = ref.watch(personalProvider)?.personId;
      if (me == null) return const {};
      final rows = await Supabase.instance.client
          .from('consents')
          .select('document, version, accepted_at')
          .eq('person_id', me)
          .order('accepted_at', ascending: true);
      // The latest agreement to each document.
      return {
        for (final r in rows)
          r['document'] as String: (
            version: r['version'] as String,
            at: DateTime.parse(r['accepted_at'] as String).toLocal(),
          ),
      };
    });

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "4 Nov" this year, "4 Nov 2025" before.
String shortDate(DateTime d) => d.year == DateTime.now().year
    ? '${d.day} ${_months[d.month - 1]}'
    : '${d.day} ${_months[d.month - 1]} ${d.year}';

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 5) return 'Active now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  if (d.inDays == 1) return 'Yesterday';
  if (d.inDays < 30) return '${d.inDays} days ago';
  return shortDate(t);
}

/// "+91 98765 43210".
String prettyPhone(String n) {
  final d = n.replaceAll(RegExp(r'\D'), '');
  if (n.startsWith('+91') && d.length == 12) {
    return '+91 ${d.substring(2, 7)} ${d.substring(7)}';
  }
  return n;
}

/// Texts with codes go out. Off: Clerk won't text Indian numbers until its
/// support switches it on for the account.
const phoneTexts = false;

/// Phone: Clerk sends the text and checks the code ([PhoneVerify]).
void showPhoneSheet(BuildContext context, WidgetRef ref, ClerkAuthState clerk) {
  final enabled =
      phoneTexts &&
      (clerk.env.user.attributes[UserAttribute.phoneNumber]?.isEnabled ??
          false);
  showAppSheet<void>(
    context,
    title: 'Phone number',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: enabled
          ? [
              const PhoneVerify(),
              const SizedBox(height: 10),
              Text(
                'Only you see it. Productions that add you by this number find you.',
                style: AppText.meta,
              ),
            ]
          : [
              Text(
                "Adding a phone number isn't available yet. You'll be able to add one here soon.",
                style: AppText.body,
              ),
            ],
    ),
  );
}

/// Change email: the new address, a code sent to it, then it's the one
/// they sign in with.
Future<void> showEmailSheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'Change email',
  builder: (_) => _ChangeEmail(outer: context),
);

class _ChangeEmail extends ConsumerStatefulWidget {
  const _ChangeEmail({required this.outer});

  final BuildContext outer;

  @override
  ConsumerState<_ChangeEmail> createState() => _ChangeEmailState();
}

class _ChangeEmailState extends ConsumerState<_ChangeEmail> {
  final _value = TextEditingController();
  final _code = TextEditingController();
  bool _tried = false;
  bool _sent = false;
  bool _busy = false;
  String? _error;

  ClerkAuthState get _clerk => ClerkSession.state!;
  String get _email => _value.text.trim().toLowerCase();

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

  bool get _valid => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email);

  Future<void> _send() async {
    setState(() => _tried = true);
    if (!_valid) return;
    if (_email == _clerk.user?.email?.toLowerCase()) {
      return setState(() => _error = "That's already your email.");
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final existing = _clerk.user?.identifierFrom(_email);
      // Added before but never confirmed: start again.
      if (existing != null) await _clerk.deleteIdentifyingData(existing);
      await _clerk
          .addIdentifyingData(_email, IdentifierType.emailAddress)
          .timeout(const Duration(seconds: 20));
      if (_clerk.user?.identifierFrom(_email) == null) {
        throw StateError('not added');
      }
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = clerkMessage(e, "Couldn't send the code. Try again."),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final ident = _clerk.user?.identifierFrom(_email);
    if (ident == null) return setState(() => _sent = false);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _clerk
          .verifyIdentifyingData(ident, _code.text)
          .timeout(const Duration(seconds: 20));
      final now = _clerk.user?.identifierFrom(_email);
      if (now?.isVerified != true) {
        return setState(() => _error = "That code didn't match. Try again.");
      }
      final old = [
        for (final e in _clerk.user?.emailAddresses ?? const <Email>[])
          if (e.id != now!.id) e,
      ];
      await _clerk.updateUser(primaryEmailAddressId: now!.id);
      // One email on the account: the old one stops signing in.
      for (final e in old) {
        try {
          await _clerk.deleteIdentifyingData(e);
        } catch (_) {
          // Kept when Clerk won't let it go (it's also a Google sign-in).
        }
      }
      await syncContact(ref);
      if (!mounted) return;
      Navigator.pop(context);
      if (widget.outer.mounted) showToast(widget.outer, 'Email updated');
    } catch (e) {
      if (mounted) {
        setState(
          () => _error =
              e is ClerkError &&
                  (e.errors?.errors?.any(
                        (x) =>
                            x.code == 'form_code_incorrect' ||
                            x.code == 'verification_failed',
                      ) ??
                      false)
              ? "That code didn't match. Try again."
              : clerkMessage(e, "Couldn't change your email. Try again."),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _error!,
              style: TextStyle(fontSize: 14, color: AppColors.danger),
            ),
          );
    if (!_sent) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('New email address'),
          AppField(
            controller: _value,
            keyboardType: TextInputType.emailAddress,
            hint: 'you@example.com',
            errorText: _tried && !_valid
                ? 'Enter a valid email address.'
                : null,
          ),
          const SizedBox(height: 10),
          Text(
            "We'll email a 6-digit code to the new address. You'll sign in with it from then on.",
            style: AppText.meta,
          ),
          error,
          const SizedBox(height: 16),
          AppButton(
            _busy ? 'Sending…' : 'Send code',
            size: ButtonSize.l,
            onTap: _busy ? null : _send,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel('Code sent to $_email'),
        AppField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          hint: '••••••',
        ),
        error,
        const SizedBox(height: 16),
        AppButton(
          _busy ? 'Checking…' : 'Confirm',
          size: ButtonSize.l,
          onTap: _code.text.length == 6 && !_busy ? _confirm : null,
        ),
        AppButton(
          'Use a different email',
          variant: ButtonVariant.plain,
          onTap: _busy
              ? null
              : () => setState(() {
                  _sent = false;
                  _error = null;
                  _code.clear();
                }),
        ),
      ],
    );
  }
}

/// Google or Apple: connect it (signing in with it once, in the browser)
/// or remove it. Email codes always work, so either can go.
void showProviderSheet(
  BuildContext context,
  ClerkAuthState clerk,
  String method,
) {
  final account = connectedAccount(clerk, method);
  showAppSheet<void>(
    context,
    title: account == null ? 'Connect $method' : method,
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: account != null
          ? [
              Text(
                account.emailAddress.isEmpty
                    ? 'You can sign in with $method.'
                    : 'You can sign in with $method as ${account.emailAddress}.',
                style: AppText.body,
              ),
              const SizedBox(height: 16),
              AppButton(
                'Remove $method',
                size: ButtonSize.l,
                variant: ButtonVariant.outline,
                onTap: () async {
                  Navigator.pop(sheet);
                  try {
                    await clerk.deleteExternalAccount(account: account);
                    if (context.mounted) showToast(context, '$method removed');
                  } catch (e) {
                    if (context.mounted) {
                      showToast(
                        context,
                        clerkMessage(e, "Couldn't remove $method. Try again."),
                      );
                    }
                  }
                },
              ),
            ]
          : [
              Text(
                "Sign in with $method once to connect it to this account. You'll be able to use either from then on.",
                style: AppText.body,
              ),
              const SizedBox(height: 16),
              AppButton(
                'Continue with $method',
                size: ButtonSize.l,
                onTap: () async {
                  Navigator.pop(sheet);
                  await ClerkSession.sso(
                    context,
                    clerk,
                    method == 'Google'
                        ? Strategy.oauthGoogle
                        : Strategy.oauthApple,
                    connect: true,
                    onError: (e) {
                      if (context.mounted) {
                        showToast(
                          context,
                          clerkMessage(
                            e,
                            "Couldn't connect $method. Try again.",
                          ),
                        );
                      }
                    },
                  );
                },
              ),
            ],
    ),
  );
}

/// The phones signed in to the account, from Clerk, with sign-out.
void showRealDevicesSheet(
  BuildContext context,
  ClerkAuthState clerk,
) => showAppSheet<void>(
  context,
  title: 'Signed-in devices',
  builder: (sheet) => Consumer(
    builder: (context, ref, _) {
      final current = clerk.session?.id;
      Future<void> signOut(Map<String, dynamic> which, String done) async {
        try {
          await accountCall('sign_out', which);
          ref.invalidate(devicesProvider);
          if (context.mounted) showToast(context, done);
        } catch (_) {
          if (context.mounted) {
            showToast(context, "Couldn't sign it out. Try again.");
          }
        }
      }

      return ref
          .watch(devicesProvider)
          .when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => Text(
              "Couldn't load your devices. Check your connection and try again.",
              style: AppText.body,
            ),
            data: (devices) {
              devices = [
                ...devices.where((d) => d.id == current),
                ...devices.where((d) => d.id != current),
              ];
              final others = devices.where((d) => d.id != current);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Group(
                    children: [
                      for (final d in devices)
                        GroupRow(
                          label: d.id == current
                              ? '${d.label} · this device'
                              : d.label,
                          detail: [
                            if (d.place.isNotEmpty) d.place,
                            d.id == current ? 'Active now' : _ago(d.lastActive),
                          ].join(' · '),
                          chevron: false,
                          trailing: d.id == current
                              ? null
                              : AppButton(
                                  'Sign out',
                                  size: ButtonSize.s,
                                  variant: ButtonVariant.outline,
                                  onTap: () => signOut({
                                    'session': d.id,
                                  }, 'Signed out of ${d.label}'),
                                ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (others.isEmpty)
                    Text('Only this device is signed in.', style: AppText.meta)
                  else
                    AppButton(
                      'Sign out of all other devices',
                      variant: ButtonVariant.outline,
                      onTap: () => signOut({
                        'keep': ?current,
                      }, 'Signed out of all other devices'),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    "Don't recognise a device? Sign it out. It will need a new code to your email to get back in.",
                    style: AppText.meta,
                  ),
                ],
              );
            },
          );
    },
  ),
);

/// "Download your data": a file of everything, opened in the browser.
Future<void> downloadData(BuildContext context) async {
  showToast(context, 'Preparing your data…');
  try {
    final r = await accountCall('export') as Map<String, dynamic>;
    await launchUrl(
      Uri.parse(r['url'] as String),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    if (context.mounted) {
      showToast(context, "Couldn't prepare your data. Try again.");
    }
  }
}
