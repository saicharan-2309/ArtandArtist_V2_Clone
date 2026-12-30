import 'shared_link.dart';
import '../../core/storage/local_cache.dart';
import '../../data/media_upload.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clerk_auth/clerk_auth.dart' show ClerkError, Status, Strategy;
import 'package:clerk_flutter/clerk_flutter.dart' show ClerkAuthState;
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/clerk_session.dart';
import '../../core/online.dart';
import '../../core/config/env.dart';
import '../../core/auth/account.dart';
import '../../core/session.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/media_pick.dart';
import '../../core/widgets/photo_crop.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../profile/edit_profile_screen.dart'
    show crafts, languages, viewerCraftsProvider;
import '../../data/profiles.dart';
import '../profile/profile_data.dart';
import '../profile/edit_work_page.dart' show ReelField;
import '../profile/profile_fields.dart';
import '../settings/legal.dart';
import '../../shell/desktop.dart';
import 'desktop_entry.dart';
import 'entry_state.dart';
import '../../core/widgets/key_tap.dart';

enum _Stage {
  intro,
  welcome,
  email,
  code,
  consent,
  about,
  intent,
  place,
  work,
  signin,
  notFound,
}

/// Someone the simulated sign-in knows (`Vp`). [viewer] is null for
/// someone new; [resume] for someone who started signing up.
class _Account {
  const _Account(
    this.name,
    this.email,
    this.note, {
    this.viewer,
    this.acting = 'self',
    this.policy = false,
    this.resume = false,
  });

  final String name;
  final String email;
  final String note;
  final String? viewer;
  final String acting;
  final bool policy;
  final bool resume;
}

const _kiran = _Account(
  'Kiran Varma',
  'kiran.varma@gmail.com',
  'Has an account',
  viewer: 'kiran',
);
const _aditi = _Account(
  'Aditi Rao',
  'aditi@konarkpictures.in',
  'Has an account · acts for Konark Pictures',
  viewer: 'aditi',
  acting: 'konark',
);
const _tara = _Account(
  'Tara Menon',
  'tara.menon@gmail.com',
  'Has an account · Terms updated since',
  viewer: 'tara',
  policy: true,
);
const _ravi = _Account(
  'Ravi Kumar',
  'ravi.kumar@gmail.com',
  "Started signing up, didn't finish",
  resume: true,
);
const _nila = _Account(
  'Nila Varghese',
  'nila.varghese@gmail.com',
  'New to Art and Artist',
);

/// Accounts the simulated Apple and Google sign-in offers (`y_`).
const _providerAccounts = {
  'apple': [_kiran, _aditi, _nila],
  'google': [_kiran, _aditi, _tara, _ravi, _nila],
};

/// Emails that already have an account in this build.
const _emailAccounts = {
  'kiran@example.com': _kiran,
  'aditi@example.com': _aditi,
  'tara@example.com': _tara,
};

String _img(String name) => 'assets/images/brand/entry/$name.jpg';

/// First run: a short intro, sign-in, the agreement, then four setup steps.
class EntryFlow extends ConsumerStatefulWidget {
  const EntryFlow({
    this.skipIntro = false,
    this.auth,
    this.personId,
    this.onFinished,
    super.key,
  });

  /// Returning visitors (after signing out) start at the welcome screen.
  final bool skipIntro;

  /// Real sign-in through Clerk; null with sample data.
  final ClerkAuthState? auth;

  /// Signed in but not set up yet: the flow starts at the agreement and
  /// saves the set-up steps to this person.
  final String? personId;

  /// Set-up saved; the gate reloads the account.
  final VoidCallback? onFinished;

  @override
  ConsumerState<EntryFlow> createState() => _EntryFlowState();
}

class _EntryFlowState extends ConsumerState<EntryFlow> {
  late _Stage _stage = widget.personId != null
      ? _Stage.consent
      : widget.skipIntro
      ? _Stage.welcome
      : _Stage.intro;

  /// Real sign-in (Clerk) rather than the sample accounts.
  bool get _real => widget.auth != null;

  /// A request to Clerk or the database is in flight.
  bool _busy = false;

  /// The code was sent for a new account rather than a sign-in.
  bool _signingUp = false;

  /// Clerk's test addresses take this code and send no email.
  static const _clerkTestCode = '424242';

  bool get _clerkTestEmail => _email.text.contains('+clerk_test');

  static bool _isNotFound(ClerkError e) =>
      e.errors?.errors?.any((x) => x.code == 'form_identifier_not_found') ??
      false;

  static String _clerkMessage(ClerkError e) =>
      e.errors?.errors?.firstOrNull?.fullMessage ??
      'Something went wrong. Try again.';

  /// No answer from Clerk: the phone is offline or can't reach it.
  static const _offline =
      "Couldn't reach Art and Artist. Check your connection and try again.";

  /// Clerk retries a failed request quietly; past this, tell the person.
  static Future<T> _limit<T>(Future<T> f) =>
      f.timeout(const Duration(seconds: 20));

  /// Can the phone reach Clerk? Checked first: offline, Clerk retries for a
  /// minute or more behind its own spinner, with nothing said.
  Future<bool> _online() async {
    if (kIsWeb) return online();
    // The publishable key is "pk_test_" + base64("<clerk host>$").
    final key = widget.auth!.config.publishableKey.split('_').last;
    final host = utf8
        .decode(base64.decode(base64.normalize(key)))
        .replaceAll(r'$', '');
    try {
      final found = await InternetAddress.lookup(
        host,
      ).timeout(const Duration(seconds: 3));
      return found.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// "Continue": signs in if the email has an account, otherwise starts
  /// a new one (unless they chose "Sign in"); either way a code is sent.
  Future<void> _sendCode() async {
    final auth = widget.auth!;
    final email = _email.text.trim().toLowerCase();
    setState(() {
      _busy = true;
      _emailError = null;
    });
    if (!await _online()) {
      if (mounted) {
        setState(() {
          _busy = false;
          _emailError = _offline;
        });
      }
      return;
    }
    try {
      try {
        await _limit(
          auth.attemptSignIn(strategy: Strategy.emailCode, identifier: email),
        );
        _signingUp = false;
      } on ClerkError catch (e) {
        if (!_isNotFound(e)) rethrow;
        if (_signingIn) {
          setState(() => _notFound = email);
          return _go(_Stage.notFound);
        }
        await _limit(
          auth.attemptSignUp(strategy: Strategy.emailCode, emailAddress: email),
        );
        _signingUp = true;
      }
      if (mounted) _go(_Stage.code);
    } on ClerkError catch (e) {
      if (mounted) setState(() => _emailError = _clerkMessage(e));
    } catch (_) {
      if (mounted) setState(() => _emailError = _offline);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Signing in with a password instead of an emailed code.
  bool _usePassword = false;
  final _password = TextEditingController();
  String? _passwordError;

  /// "Sign in": email and password, for accounts that have one.
  Future<void> _signInPassword() async {
    final auth = widget.auth!;
    final email = _email.text.trim().toLowerCase();
    setState(() {
      _busy = true;
      _emailError = null;
      _passwordError = null;
    });
    if (!await _online()) {
      if (mounted) {
        setState(() {
          _busy = false;
          _passwordError = _offline;
        });
      }
      return;
    }
    try {
      await _limit(
        auth.attemptSignIn(
          strategy: Strategy.password,
          identifier: email,
          password: _password.text,
        ),
      );
      if (auth.user == null && mounted) {
        setState(() => _passwordError = 'Email or password is wrong.');
      }
    } on ClerkError catch (e) {
      final wrong =
          _isNotFound(e) ||
          (e.errors?.errors?.any(
                (x) =>
                    x.code == 'form_password_incorrect' ||
                    x.code == 'strategy_for_user_invalid',
              ) ??
              false);
      if (mounted) {
        setState(
          () => _passwordError = wrong
              ? 'Email or password is wrong.'
              : _clerkMessage(e),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _passwordError = _offline);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Checks the code with Clerk. Once it's right the gate takes over.
  Future<void> _verifyCode(String code) async {
    if (_busy) return;
    final auth = widget.auth!;
    setState(() {
      _busy = true;
      _codeError = null;
    });
    if (!await _online()) {
      if (mounted) {
        setState(() {
          _busy = false;
          _codeError = _offline;
        });
      }
      return;
    }
    try {
      if (_signingUp) {
        await _limit(
          auth.attemptSignUp(strategy: Strategy.emailCode, code: code),
        );
      } else {
        await _limit(
          auth.attemptSignIn(strategy: Strategy.emailCode, code: code),
        );
      }
      if (auth.user == null && mounted) {
        // The code was right but the account needs more than we ask for
        // (a Clerk setting, such as a required password).
        final held = auth.client.signUp?.status == Status.missingRequirements;
        setState(
          () => _codeError = held
              ? "We couldn't finish creating your account. Try again in a moment."
              : "That code didn't match. Check it and try again.",
        );
      }
    } on ClerkError catch (e) {
      bool has(String code) =>
          e.errors?.errors?.any((x) => x.code == code) ?? false;
      if (mounted) {
        setState(
          () => _codeError = has('verification_failed')
              // After a few wrong tries the code stops working.
              ? 'Too many wrong codes. Tap "Resend code" to get a new one.'
              : has('form_code_incorrect')
              ? "That code didn't match. Check it and try again."
              : _clerkMessage(e),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _codeError = _offline);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _emailError;
  int _slide = 0;

  // Collected answers.
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  bool _terms = false;
  bool _adult = false;
  bool _productEmails = false;
  String? _craft;

  /// The chosen craft's id ("cinematographer"); tiles hold labels.
  String get _craftId =>
      craftCatalog.where((c) => c.label == _craft).firstOrNull?.id ??
      'cinematographer';
  bool _moreCrafts = false;
  final Set<String> _intents = {};
  String? _city;
  final Set<String> _langs = {};
  bool _travel = false;
  bool _startNow = true;
  DateTime? _startFrom;
  late final _cityText = TextEditingController();

  // "Show your work": optional, kept on this device for now.
  Reel? _reel;
  Reel? _reelDraft;
  final List<Media> _work = [];
  String _workLink = '';

  /// Languages people in each city usually work in (`z$`).
  static const _cityLanguages = {
    'Hyderabad': ['Telugu', 'Hindi', 'English'],
    'Mumbai': ['Hindi', 'Marathi', 'English'],
    'Chennai': ['Tamil', 'English'],
    'Kochi': ['Malayalam', 'English'],
    'Bengaluru': ['Kannada', 'English'],
    'Kolkata': ['Bengali', 'Hindi', 'English'],
  };
  Media? _photo;

  static const _testCode = '246810';

  /// Signing in (rather than creating an account), and who we couldn't find.
  bool _signingIn = false;
  String _notFound = '';

  /// Seconds before the email code can be sent again.
  int _resendIn = 0;
  Timer? _resendTimer;

  void _startResend() {
    _resendTimer?.cancel();
    _resendIn = 30;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _resendIn <= 1) {
        t.cancel();
        if (mounted) setState(() => _resendIn = 0);
        return;
      }
      setState(() => _resendIn--);
    });
  }

  /// An existing account: straight in, as them (`Zr`).
  void _welcomeBack(_Account a) {
    final first = a.name.split(' ').first;
    ref.read(onboardedProvider.notifier).finish();
    AppSession.switchTo(
      a.viewer!,
      acting: a.acting,
      policyUpdate: a.policy,
      toast: a.acting == 'self'
          ? 'Welcome back, $first'
          : "Welcome back, $first. You're acting for "
                '${ref.read(catalogProvider).org(a.acting).name}.',
    );
  }

  /// After the provider or the email code (`ji`).
  void _identified({required String label, _Account? account}) {
    if (account?.viewer != null) return _welcomeBack(account!);
    if (account != null && account.resume) {
      // Ravi started before: his name and craft are kept (`Ux`).
      _name.text = account.name;
      _craft = craftCatalog.firstWhere((c) => c.id == 'editor').label;
      showToast(context, 'Welcome back, Ravi. Pick up where you left off.');
      return _go(_Stage.about);
    }
    if (_signingIn) {
      setState(() => _notFound = label);
      return _go(_Stage.notFound);
    }
    if (account != null && _name.text.isEmpty) _name.text = account.name;
    _go(_Stage.consent);
  }

  /// Apple or Google: the browser with Clerk, or the sample accounts.
  void _continueWith(String kind) => _real ? _sso(kind) : _pickAccount(kind);

  /// Opens Google or Apple in the browser; Clerk finishes the sign-in when
  /// the browser hands back to the app, and the gate takes over.
  Future<void> _sso(String kind) async {
    final name = kind == 'google' ? 'Google' : 'Apple';
    if (!await _online()) {
      if (mounted) showToast(context, _offline);
      return;
    }
    if (!mounted) return;
    try {
      await _limit(
        ClerkSession.sso(
          context,
          widget.auth!,
          kind == 'google' ? Strategy.oauthGoogle : Strategy.oauthApple,
          onError: (_) {
            if (mounted) {
              showToast(context, "Couldn't continue with $name. Try again.");
            }
          },
        ),
      );
    } catch (_) {
      if (mounted) showToast(context, _offline);
    }
  }

  /// "Choose an account" / "Sign in with Apple" (`j_`).
  void _pickAccount(String kind) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              kind == 'google' ? 'Choose an account' : 'Sign in with Apple',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'to continue to Art and Artist',
              style: TextStyle(fontSize: 15, color: AppColors.text2),
            ),
            const SizedBox(height: 12),
            for (final a in _providerAccounts[kind]!)
              Pressable(
                semanticLabel: a.name,
                onTap: () {
                  Navigator.pop(sheet);
                  _identified(label: a.email, account: a);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.fill,
                        child: Text(
                          a.name[0],
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              kind == 'apple' ? 'Hide my email' : a.email,
                              style: AppText.meta,
                            ),
                            Text(a.note, style: AppText.small),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            AppButton(
              'Cancel',
              size: ButtonSize.l,
              variant: ButtonVariant.plain,
              onTap: () => Navigator.pop(sheet),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  void initState() {
    super.initState();
    for (final c in [_email, _code, _password, _name, _cityText]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    for (final c in [_email, _code, _name, _cityText]) {
      c.dispose();
    }
    super.dispose();
  }

  void _go(_Stage s) {
    // Seen once (or skipped), the slides don't come back on this phone.
    if (_stage == _Stage.intro && s != _Stage.intro) {
      ref.read(prefsBoxProvider).put(Onboarded.introSeenKey, '1');
    }
    if (s == _Stage.code && _stage != _Stage.code) {
      _code.clear();
      _codeError = null;
      _startResend();
    }
    setState(() => _stage = s);
  }

  void _back() {
    final order = _Stage.values;
    final i = order.indexOf(_stage);
    if (_stage == _Stage.signin) return _go(_Stage.welcome);
    if (_stage == _Stage.notFound) return _go(_Stage.signin);
    if (_stage == _Stage.code && _signingIn) return _go(_Stage.signin);
    if (_stage == _Stage.consent) {
      if (widget.personId != null) {
        if (widget.auth case final auth?) ClerkSession.signOut(auth);
        return;
      }
      return _go(_Stage.welcome);
    }
    if (i > 1) _go(order[i - 1]);
  }

  void _finish() {
    final c = ref.read(catalogProvider);
    final base = ref.read(profilePersonProvider(c.viewer.id));
    // The chosen craft goes into every save below as well as the account
    // save: signed in, each of these updates the database too, and one
    // made from the empty profile could land last and blank the craft.
    final chosen = craftCatalog.where((d) => d.label == _craft).firstOrNull;
    ref
        .read(viewerProfileProvider.notifier)
        .save(
          person: base.copyWith(
            role: chosen?.person ?? base.role,
            craft: chosen?.id ?? base.craft,
            name: _name.text.trim().isEmpty ? base.name : _name.text.trim(),
            city: _city ?? base.city,
            photo: _photo,
            languages: _langs.isEmpty
                ? base.languages
                : [
                    for (final l in languages)
                      if (_langs.contains(l)) l,
                  ],
          ),
          bio: ref.read(bioProvider(c.viewer.id)) ?? '',
        );
    if (_craft != null) ref.read(viewerCraftsProvider.notifier).set([_craft!]);
    if (_intents.isNotEmpty) ref.read(intentsProvider.notifier).set(_intents);
    final a = ref.read(availabilityProvider);
    ref
        .read(availabilityProvider.notifier)
        .set(
          a.copyWith(
            open:
                _intents.contains('work') ||
                _intents.contains('collab') ||
                a.open,
            fromNow: _startNow || _startFrom == null,
            from: _startNow ? null : _startFrom,
            where: '${_city ?? base.city}${_travel ? ' · will travel' : ''}',
          ),
        );
    // Work added during sign-up goes straight to the profile.
    if (_work.isNotEmpty) {
      ref.read(viewerPortfolioProvider.notifier).set([
        for (final m in _work) WorkImage(m, ''),
        ...ref.read(portfolioProvider(c.viewer.id)),
      ]);
    }
    final edit = ref.read(viewerEditProfileProvider);
    ref
        .read(viewerEditProfileProvider.notifier)
        .set(
          edit.copyWith(
            craft: chosen?.id ?? edit.craft,
            openToTravel: _travel,
            featured: [
              if (_workLink.isNotEmpty)
                FeaturedWork.external('w-onboard', 'Selected work', _workLink),
              ...edit.featured,
            ],
            reelDraft: () => _reelDraft ?? edit.reelDraft,
          ),
        );
    if (_reel != null) {
      final extra = ref.read(profileExtraProvider(c.viewer.id));
      ref.read(viewerExtraProvider.notifier).set(extra.copyWith(reel: _reel));
    }
    if (_real && widget.personId != null) {
      _saveAccount(base.name, base.city);
      return;
    }
    ref.read(onboardedProvider.notifier).finish();
  }

  /// Real sign-up: the set-up steps go to the database, then the gate
  /// reloads the account and opens the app.
  Future<void> _saveAccount(String fallbackName, String fallbackCity) async {
    final craft = craftCatalog.where((d) => d.id == _craftId).firstOrNull;
    final city = _city ?? fallbackCity;
    setState(() => _busy = true);
    try {
      // Photos go up first; the profile then points at them.
      final photo = await mediaUploader.pathFor(_photo);
      final work = [for (final m in _work) ?await mediaUploader.pathFor(m)];
      await ref
          .read(accountRepositoryProvider)
          .completeOnboarding(
            widget.personId!,
            Onboarding(
              name: _name.text.trim().isEmpty
                  ? fallbackName
                  : _name.text.trim(),
              headline: craft?.person ?? '',
              craft: craft?.id ?? '',
              otherCrafts: const [],
              city: city,
              languages: [
                for (final l in languages)
                  if (_langs.contains(l)) l,
              ],
              intents: _intents,
              openToWork:
                  _intents.contains('work') || _intents.contains('collab'),
              availableFrom: _startNow ? null : _startFrom,
              openToTravel: _travel,
              workWhere: '$city${_travel ? ' · will travel' : ''}',
              productEmails: _productEmails,
              photoPath: photo,
              workPaths: work,
            ),
          );
      widget.onFinished?.call();
    } catch (_) {
      if (mounted) {
        showToast(
          context,
          "Couldn't save your profile. Check your connection and try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // On a desktop the intro's art and messages sit beside the form
    // (see [DesktopEntry]), so the phone intro slides are skipped.
    final desktop = Desktop.of(context);
    final page = PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: KeyedSubtree(
          key: ValueKey('$_stage$_slide'),
          child: switch (_stage) {
            _Stage.intro => desktop ? _welcome() : _intro(),
            _Stage.welcome => _welcome(),
            _Stage.email => _emailPage(),
            _Stage.code => _codePage(),
            _Stage.consent => _consentPage(),
            _Stage.about => _aboutStep(),
            _Stage.intent => _intentStep(),
            _Stage.place => _placeStep(),
            _Stage.work => _workStep(),
            _Stage.signin => _signInPage(),
            _Stage.notFound => _notFoundPage(),
          },
        ),
      ),
    );
    // A shared link opened before signing in: its public card on top.
    final shared = switch (_stage) {
      _Stage.intro ||
      _Stage.welcome ||
      _Stage.email ||
      _Stage.code ||
      _Stage.signin => SharedLink.pending,
      _ => null,
    };
    final withCard = shared == null
        ? page
        : Column(
            children: [
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    desktop ? 24 : 12,
                    16,
                    desktop ? 4 : 8,
                  ),
                  child: SharedLinkCard(shared, compact: !desktop),
                ),
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: page,
                ),
              ),
            ],
          );
    if (!desktop) return withCard;
    return DesktopEntry(
      art: [for (final s in _slides) (_img(s.$1), s.$2, s.$3)],
      child: withCard,
    );
  }

  // ── Intro ────────────────────────────────────────────────────────────

  static const _slides = [
    (
      'search',
      'Find the people behind the work',
      'Discover crew, cast and productions by craft, city and language.',
      'Real people, real work',
    ),
    (
      'star',
      'Credits you can trust',
      "Credits come from productions, and you accept them. No one can claim a film they didn't work on.",
      'Verified credits from real productions',
    ),
    (
      'camera',
      'Find your next role',
      'Roles that fit your craft and dates come to you. Show interest, and the production decides whether to talk.',
      'No fees to apply, ever',
    ),
  ];

  /// `.intro`: the art in the top 70%, a shade to #111, Skip, then the
  /// text, dots and the white button 34 from the bottom.
  Widget _intro() {
    final (img, title, body, chip) = _slides[_slide];
    final last = _slide == _slides.length - 1;
    final pad = MediaQuery.paddingOf(context);
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      body: GestureDetector(
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v < -200 && !last) setState(() => _slide++);
          if (v > 200 && _slide > 0) setState(() => _slide--);
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: h * 0.7,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                child: Image.asset(
                  _img(img),
                  key: ValueKey(img),
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, 0.24),
                  width: double.infinity,
                  height: double.infinity,
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.18, 0.52, 0.70, 1],
                  colors: [
                    Color(0x40000000),
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0xFF111111),
                    Color(0xFF111111),
                  ],
                ),
              ),
            ),
            Positioned(
              top: pad.top + 10,
              right: 18,
              child: _pillButton('Skip', () => _go(_Stage.welcome)),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: 34 + pad.bottom,
              child: Column(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 176),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 31,
                            fontWeight: FontWeight.w600,
                            height: 1.08,
                            letterSpacing: -0.31,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: Text(
                            body,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.45,
                              color: Color(0xD9FFFFFF),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x24FFFFFF),
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.check,
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                chip,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _slides.length; i++)
                        TapDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _slide = i),
                          child: SizedBox.square(
                            dimension: 24,
                            child: Center(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                width: i == _slide ? 22 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: i == _slide
                                      ? Colors.white
                                      : const Color(0x66FFFFFF),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Pressable(
                    semanticLabel: last ? 'Get started' : 'Next',
                    onTap: () =>
                        last ? _go(_Stage.welcome) : setState(() => _slide++),
                    child: Container(
                      height: 54,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: Text(
                        last ? 'Get started' : 'Next',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF111111),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pillButton(String label, VoidCallback onTap) => Pressable(
    semanticLabel: label,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0x2EFFFFFF),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    ),
  );

  // ── Welcome / sign-in ───────────────────────────────────────────────

  /// `.entry-home`: the chair art (60% of the screen, the body rising
  /// 120 over it), the line, three sign-in buttons, Sign in, legal links.
  Widget _welcome() {
    final pad = MediaQuery.paddingOf(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final art = (h * 0.6).clamp(340.0, 600.0);
    final surface = AppColors.surface;

    void provider(String kind) {
      _signingIn = false;
      _continueWith(kind);
    }

    return Scaffold(
      backgroundColor: surface,
      body: SingleChildScrollView(
        child: Stack(
          children: [
            SizedBox(
              height: art,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(_img('chair'), fit: BoxFit.cover),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, 0.16, 0.42, 0.62, 0.80, 0.96],
                        colors: [
                          const Color(0x52000000),
                          const Color(0x00000000),
                          const Color(0x00000000),
                          surface.withValues(alpha: 0.35),
                          surface.withValues(alpha: 0.82),
                          surface,
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: pad.top + 14,
                    left: 22,
                    child: Image.asset(
                      'assets/images/brand/logo.png',
                      height: 30,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                art - 120,
                24,
                (pad.bottom).clamp(24.0, double.infinity),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Where film people find each other and build a record of their work.',
                    style: TextStyle(
                      fontSize: (w * 0.072).clamp(24.0, 29.0),
                      fontWeight: FontWeight.w600,
                      height: 1.16,
                      letterSpacing: -0.29,
                    ),
                  ),
                  const SizedBox(height: 4 + 14),
                  _providerButton(
                    'Continue with Apple',
                    const Icon(Icons.apple, color: Colors.white, size: 19),
                    dark: true,
                    onTap: () => provider('apple'),
                  ),
                  const SizedBox(height: 10),
                  _providerButton(
                    'Continue with Google',
                    const Text(
                      'G',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF4285F4),
                      ),
                    ),
                    onTap: () => provider('google'),
                  ),
                  const SizedBox(height: 10),
                  _providerButton(
                    'Continue with email',
                    const Icon(LucideIcons.mail, size: 17),
                    onTap: () {
                      _signingIn = false;
                      _go(_Stage.email);
                    },
                  ),
                  const SizedBox(height: 14 + 4),
                  Center(
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: TapDetector(
                        onTap: () {
                          _signingIn = true;
                          _go(_Stage.signin);
                        },
                        child: const Text.rich(
                          TextSpan(
                            text: 'Already on Art and Artist? ',
                            children: [
                              TextSpan(
                                text: 'Sign in',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          style: TextStyle(fontSize: 15, height: 1.4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14 + 6),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      for (final (i, d) in [
                        LegalDoc.terms,
                        LegalDoc.privacy,
                        LegalDoc.guidelines,
                      ].indexed) ...[
                        if (i > 0)
                          Text(
                            ' · ',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.text2,
                            ),
                          ),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: TapDetector(
                            onTap: () => openLegal(context, d),
                            child: Text(
                              switch (d) {
                                LegalDoc.terms => 'Terms',
                                LegalDoc.privacy => 'Privacy',
                                _ => 'Community guidelines',
                              },
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.text2,
                                decoration: TextDecoration.underline,
                                decorationColor: AppColors.text2,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Email + code ────────────────────────────────────────────────────

  /// `.auth`: back, a 28px title with an optional lede, then a 16px-gap
  /// stack. [low] pushes the heading and content to the bottom.
  Widget _plainPage({
    required String title,
    String? lede,
    bool low = false,
    required List<Widget> children,
  }) {
    final pad = MediaQuery.paddingOf(context);
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 28,
            height: 1.1,
            letterSpacing: -0.28,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (lede != null) ...[
          const SizedBox(height: 6),
          Text(
            lede,
            style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
          ),
        ],
      ],
    );
    final body = [
      for (final (i, c) in children.indexed) ...[
        if (i > 0) const SizedBox(height: 16),
        c,
      ],
    ];
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            pad.top + 6,
            24,
            (low ? 56 : 34) + pad.bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  box.maxHeight - pad.top - 6 - (low ? 56 : 34) - pad.bottom,
            ),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Transform.translate(
                      offset: const Offset(-8, 0),
                      child: SizedBox.square(
                        dimension: 40,
                        child: IconButton(
                          tooltip: 'Back',
                          padding: EdgeInsets.zero,
                          icon: const Icon(LucideIcons.chevronLeft, size: 26),
                          onPressed: _back,
                        ),
                      ),
                    ),
                  ),
                  if (low) const Spacer() else const SizedBox(height: 18),
                  if (low) const SizedBox(height: 18),
                  head,
                  const SizedBox(height: 24),
                  ...body,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool get _emailOk =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim());

  /// Set once Continue is pressed with a bad address (`$4`).
  bool _emailTried = false;

  /// Field label, email field, the no-password note and Continue (`$4`).
  List<Widget> _emailForm() => [
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Email'),
        AppField(
          controller: _email,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          textCapitalization: TextCapitalization.none,
          hint: 'you@example.com',
          errorText: _emailTried && !_emailOk
              ? 'Enter an email address, like name@example.com.'
              : _emailError,
        ),
      ],
    ),
    if (_usePassword)
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Password'),
          AppField(
            controller: _password,
            obscureText: true,
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.none,
            hint: 'Your password',
            errorText: _passwordError,
          ),
        ],
      )
    else
      Text(
        "We'll send you a 6-digit code. No password needed.",
        style: TextStyle(fontSize: 15, height: 1.35, color: AppColors.text2),
      ),
    AppButton(
      _usePassword ? 'Sign in' : 'Continue',
      size: ButtonSize.l,
      expand: true,
      busy: _busy,
      onTap: () {
        if (!_emailOk) return setState(() => _emailTried = true);
        _emailTried = false;
        if (_usePassword) {
          if (_password.text.isEmpty) {
            return setState(() => _passwordError = 'Enter your password.');
          }
          return unawaited(_signInPassword());
        }
        if (_real) {
          _sendCode();
        } else {
          _go(_Stage.code);
        }
      },
    ),
    if (_real)
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() {
            _usePassword = !_usePassword;
            _passwordError = null;
            _emailError = null;
          }),
          child: Center(
            child: Text(
              _usePassword
                  ? 'Get a code by email instead'
                  : 'Sign in with a password instead',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
  ];

  Widget _emailPage() =>
      _plainPage(title: 'Continue with email', children: _emailForm());

  String? _codeError;

  void _checkCode(String code) {
    if (_real) {
      _verifyCode(code);
      return;
    }
    if (code != _testCode) {
      return setState(
        () => _codeError = "That code didn't match. Check it and try again.",
      );
    }
    _codeError = null;
    final email = _email.text.trim().toLowerCase();
    _identified(label: email, account: _emailAccounts[email]);
  }

  /// "Check your email" with the test code (`C_`).
  Widget _codePage() => _plainPage(
    title: 'Check your email',
    children: [
      Text.rich(
        TextSpan(
          text: 'Enter the 6-digit code for ',
          children: [
            TextSpan(
              text: _email.text.trim(),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const TextSpan(text: '.'),
          ],
        ),
        style: TextStyle(fontSize: 15, height: 1.35, color: AppColors.text2),
      ),
      // Sample mode always; with Clerk, only for its test addresses.
      if (!_real)
        TestCodeNote(
          what: 'email',
          code: _testCode,
          onUse: () {
            _code.text = _testCode;
            _checkCode(_testCode);
          },
        )
      else if (_clerkTestEmail && !Env.isProd && !kReleaseMode)
        TestCodeNote(
          what: 'email',
          code: _clerkTestCode,
          onUse: () {
            _code.text = _clerkTestCode;
            _checkCode(_clerkTestCode);
          },
        ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            hint: '••••••',
            textAlign: TextAlign.center,
            fontSize: 26,
            errorText: _codeError,
            onChanged: (v) {
              final d = v.replaceAll(RegExp(r'\D'), '');
              if (d != v) _code.text = d;
              setState(() => _codeError = null);
              if (d.length == 6) _checkCode(d);
            },
          ),
        ],
      ),
      AppButton(
        'Verify',
        size: ButtonSize.l,
        expand: true,
        busy: _busy,
        onTap: _code.text.length == 6 ? () => _checkCode(_code.text) : null,
      ),
      Wrap(
        children: [
          if (_resendIn > 0)
            Text(
              'Resend code in ${_resendIn}s',
              style: TextStyle(fontSize: 15, color: AppColors.text2),
            )
          else
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: () {
                  _startResend();
                  _code.clear();
                  setState(() => _codeError = null);
                  if (_real) {
                    unawaited(
                      widget.auth!
                          .resendCode(Strategy.emailCode)
                          .then((_) {}, onError: (Object _) {}),
                    );
                  }
                },
                child: const Text(
                  'Resend code',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          Text(' · ', style: TextStyle(fontSize: 15, color: AppColors.text2)),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              onTap: () => _go(_signingIn ? _Stage.signin : _Stage.email),
              child: const Text(
                'Change email',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  /// `.auth-btn`: 52 tall, 14 radius, a 1px edge, 15px semibold.
  Widget _providerButton(
    String label,
    Widget icon, {
    bool dark = false,
    required VoidCallback onTap,
  }) => Pressable(
    semanticLabel: label,
    onTap: onTap,
    child: Container(
      height: 52,
      decoration: BoxDecoration(
        color: dark ? Colors.black : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: dark
            ? null
            : Border.all(color: AppColors.text.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          icon,
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: dark ? Colors.white : AppColors.text,
            ),
          ),
        ],
      ),
    ),
  );

  Widget get _appleButton => _providerButton(
    'Continue with Apple',
    const Icon(Icons.apple, color: Colors.white, size: 19),
    dark: true,
    onTap: () => _continueWith('apple'),
  );

  Widget get _googleButton => _providerButton(
    'Continue with Google',
    const Text(
      'G',
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: Color(0xFF4285F4),
      ),
    ),
    onTap: () => _continueWith('google'),
  );

  /// "Sign in": Apple, Google, or an email code (`w_`).
  Widget _signInPage() => _plainPage(
    title: 'Sign in',
    lede: 'Welcome back. Use the way you joined.',
    low: true,
    children: [
      _appleButton,
      _googleButton,
      Row(
        children: [
          Expanded(
            child: Divider(
              height: 1,
              color: AppColors.text.withValues(alpha: 0.12),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'or',
              style: TextStyle(fontSize: 13, color: AppColors.text2),
            ),
          ),
          Expanded(
            child: Divider(
              height: 1,
              color: AppColors.text.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
      ..._emailForm(),
    ],
  );

  /// "n•••@example.com" (`z7`).
  static String _masked(String email) {
    final at = email.indexOf('@');
    if (at < 1) return email;
    return '${email[0]}•••${email.substring(at)}';
  }

  /// Signing in with an identity that has no account (`notfound`).
  Widget _notFoundPage() => _plainPage(
    title: 'No account yet',
    children: [
      Text.rich(
        TextSpan(
          text: "We couldn't find an Art and Artist account for ",
          children: [
            TextSpan(
              text: _masked(_notFound),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const TextSpan(text: '. Nothing was created.'),
          ],
        ),
        style: const TextStyle(fontSize: 17, height: 1.45),
      ),
      Text(
        "If you've used Art and Artist before, try the way you signed up the first time: Apple, Google or another email.",
        style: TextStyle(fontSize: 15, height: 1.35, color: AppColors.text2),
      ),
      AppButton(
        'Create an account',
        size: ButtonSize.l,
        expand: true,
        onTap: () {
          _signingIn = false;
          _go(_Stage.consent);
        },
      ),
      AppButton(
        'Try another way',
        size: ButtonSize.l,
        expand: true,
        variant: ButtonVariant.secondary,
        onTap: () => _go(_Stage.signin),
      ),
    ],
  );

  // ── Consent ─────────────────────────────────────────────────────────

  /// "Before you join" (`b_`): what to know, the two required checks,
  /// optional product emails, then Agree and continue.
  Widget _consentPage() {
    final hair = AppColors.text.withValues(alpha: 0.08);
    Widget h(String text, {String? tag, bool quiet = false}) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
          if (tag != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: quiet
                    ? AppColors.text.withValues(alpha: 0.08)
                    : AppColors.action.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                tag,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: quiet ? AppColors.text2 : AppColors.action,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    Widget know(
      IconData icon,
      String title,
      String line,
      String full,
      LegalDoc doc,
    ) => InkWell(
      onTap: () => showAppSheet<void>(
        context,
        title: '',
        tall: true,
        builder: (_) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 28,
                height: 1.1,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Text(full, style: const TextStyle(fontSize: 17, height: 1.45)),
            const SizedBox(height: 16),
            LegalDocBody(doc),
          ],
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.actionTint,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: AppColors.action),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      line,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: AppColors.text2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(LucideIcons.chevronRight, size: 18, color: AppColors.text3),
            ],
          ),
        ),
      ),
    );

    Widget check(bool value, ValueChanged<bool> onChanged, Widget label) =>
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: TapDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(!value),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: value ? AppColors.text : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: value
                              ? AppColors.text
                              : AppColors.text.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      child: value
                          ? Icon(
                              LucideIcons.check,
                              size: 14,
                              color: AppColors.surface,
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: label),
                  ],
                ),
              ),
            ),
          ),
        );

    TextSpan link(String text, LegalDoc doc) => TextSpan(
      text: text,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: AppColors.action,
        decoration: TextDecoration.underline,
      ),
      recognizer: TapGestureRecognizer()..onTap = () => openLegal(context, doc),
    );

    final missing = [
      if (!_terms) 'agreement to the Terms',
      if (!_adult) "confirmation that you're 18 or older",
    ];

    return _plainPage(
      title: 'Before you join',
      children: [
        Transform.translate(
          offset: const Offset(0, -4),
          child: Text(
            'A few things to know about how Art and Artist works.',
            style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            h('What to know'),
            const SizedBox(height: 4),
            know(
              LucideIcons.badgeCheck,
              'Your work and credits',
              'Credits come from productions. You accept or correct them.',
              'Finding each other, working together, and a true record of work. Credits come from productions; you accept or correct them.',
              LegalDoc.terms,
            ),
            Divider(height: 1, color: hair),
            know(
              LucideIcons.lock,
              'Your privacy',
              'Your phone number is never public. We never sell personal data.',
              'Your profile, work and messages, to run Art and Artist. Your phone number is never public. We never sell personal data.',
              LegalDoc.privacy,
            ),
            Divider(height: 1, color: hair),
            know(
              LucideIcons.users,
              'How people treat each other',
              'Real identities, honest roles, no fees to apply or audition.',
              'Real identities, no fees to apply or audition, no harassment, honest roles.',
              LegalDoc.guidelines,
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            h('To join, confirm', tag: 'Required'),
            const SizedBox(height: 4),
            check(
              _terms,
              (v) => setState(() => _terms = v),
              Text.rich(
                TextSpan(
                  text: 'I agree to the ',
                  children: [
                    link('Terms of Service', LegalDoc.terms),
                    const TextSpan(text: ' and have read the '),
                    link('Privacy Policy', LegalDoc.privacy),
                  ],
                ),
                style: const TextStyle(fontSize: 15, height: 1.4),
              ),
            ),
            check(
              _adult,
              (v) => setState(() => _adult = v),
              const Text(
                "I'm 18 or older",
                style: TextStyle(fontSize: 15, height: 1.4),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: hair)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: h('Product emails', tag: 'Optional', quiet: true),
                    ),
                    Text(
                      'Occasional emails about new features. Off unless you turn it on.',
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.35,
                        color: AppColors.text2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AppToggle(
                value: _productEmails,
                onChanged: (v) => setState(() => _productEmails = v),
                label: 'Product emails (optional)',
              ),
            ],
          ),
        ),
        AppButton(
          'Agree and continue',
          size: ButtonSize.l,
          expand: true,
          onTap: missing.isEmpty ? () => _go(_Stage.about) : null,
        ),
        if (missing.isNotEmpty)
          Text(
            'To continue, add ${missing.join(' and ')}.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.35,
              color: AppColors.text2,
            ),
          ),
      ],
    );
  }

  // ── Setup steps ─────────────────────────────────────────────────────

  /// `.ob`: art (34% of the screen), back and skip over it, then the
  /// body rising 26 into it: progress, "Step n of 4", title, lede, the
  /// step, and a sticky footer with the button and what's missing.
  Widget _step({
    required int n,
    required String image,
    required String title,
    required String subtitle,
    required List<Widget> children,
    required VoidCallback? onContinue,
    String? hint,
    String cta = 'Continue',
    bool optional = false,
  }) {
    final pad = MediaQuery.paddingOf(context);
    final h = MediaQuery.sizeOf(context).height;
    final surface = AppColors.surface;
    final top = (h * 0.34).clamp(200.0, 320.0);
    const total = 4;
    const optionalSteps = {4};

    Widget floatBtn(
      Widget child, {
      required VoidCallback onTap,
      String? label,
    }) => Pressable(semanticLabel: label, onTap: onTap, child: child);

    final content = <Widget>[
      // The body rises 26 into the art (`margin-top: -26px`).
      SizedBox(
        height: top - 26,
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: top,
          maxHeight: top,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(_img(image), fit: BoxFit.cover),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.28, 0.58, 0.84, 1],
                    colors: [
                      const Color(0x42000000),
                      const Color(0x00000000),
                      const Color(0x00000000),
                      surface.withValues(alpha: 0.7),
                      surface,
                    ],
                  ),
                ),
              ),
              Positioned(
                top: pad.top + 4,
                left: 16,
                right: 16,
                child: Row(
                  children: [
                    floatBtn(
                      label: 'Back',
                      onTap: _back,
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: Color(0xF0FFFFFF),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x2E000000),
                              blurRadius: 10,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          LucideIcons.chevronLeft,
                          size: 24,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (optional)
                      floatBtn(
                        label: 'Skip for now',
                        onTap: _finish,
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xE6FFFFFF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Skip for now',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: 'Profile setup',
              value: 'Step $n of $total${optional ? ', optional' : ''}',
              child: Row(
                children: [
                  for (var i = 1; i <= total; i++) ...[
                    if (i > 1) const SizedBox(width: 5),
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: i <= n
                              ? AppColors.action
                              : optionalSteps.contains(i)
                              ? Colors.transparent
                              : AppColors.text.withValues(alpha: 0.12),
                          border: i > n && optionalSteps.contains(i)
                              ? Border.all(
                                  color: AppColors.text.withValues(alpha: 0.22),
                                )
                              : null,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10 + 2),
            ExcludeSemantics(
              child: Row(
                children: [
                  Text(
                    'Step $n of $total',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text2,
                    ),
                  ),
                  if (optional) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.text.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Optional',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                height: 1.1,
                letterSpacing: -0.28,
              ),
            ),
            const SizedBox(height: 10 - 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: AppColors.text2,
              ),
            ),
            const SizedBox(height: 6 + 10),
            ...children,
          ],
        ),
      ),
    ];
    final footer = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.22],
          colors: [surface.withValues(alpha: 0), surface],
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        14,
        24,
        (pad.bottom).clamp(14.0, double.infinity),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppButton(cta, size: ButtonSize.l, expand: true, onTap: onContinue),
          if (onContinue == null && hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                hint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.35,
                  color: AppColors.text2,
                ),
              ),
            ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: surface,
      body: _StickyFooter(content: content, footer: footer),
    );
  }

  static const _mainCrafts = [
    'Direction',
    'Writing',
    'Acting',
    'Cinematography',
    'Editing',
    'Sound',
  ];

  Widget _aboutStep() {
    final others = crafts
        .where((c) => !_mainCrafts.contains(c) && c != 'Camera crew')
        .toList();
    final shown = _moreCrafts ? [..._mainCrafts, ...others] : _mainCrafts;
    final name = _name.text.trim();
    return _step(
      n: 1,
      image: 'badge',
      title: 'About you',
      subtitle: "The name you're credited by, and the craft you're known for.",
      hint: missingHint([
        if (_name.text.trim().isEmpty) 'your name',
        if (_craft == null) 'your main craft',
      ]),
      onContinue: name.isNotEmpty && _craft != null
          ? () => _go(_Stage.intent)
          : null,
      children: [
        Row(
          children: [
            if (_photo != null)
              ClipOval(
                child: SizedBox.square(dimension: 88, child: AppPhoto(_photo)),
              )
            else
              Container(
                width: 88,
                height: 88,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.fillStrong,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  name.isEmpty
                      ? 'Y'
                      : name
                            .split(RegExp(r'\s+'))
                            .where((w) => w.isNotEmpty)
                            .take(2)
                            .map((w) => w[0].toUpperCase())
                            .join(),
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text2,
                  ),
                ),
              ),
            const SizedBox(width: 16),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () async {
                  final m = await pickProfilePhoto(context);
                  if (m != null) setState(() => _photo = m);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.camera, size: 14, color: AppColors.text),
                      const SizedBox(width: 4),
                      Text(
                        _photo == null
                            ? 'Add a photo (optional)'
                            : 'Change photo',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const FieldLabel('Your name'),
        AppField(
          controller: _name,
          autofocus: true,
          hint: 'As it appears in credits',
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 20),
        const FieldLabel('Your main craft'),
        GridView(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            mainAxisExtent: 58,
          ),
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final c in shown)
              _Tile(
                label: c,
                on: _craft == c,
                onTap: () => setState(() => _craft = c),
              ),
          ],
        ),
        if (!_moreCrafts)
          TextButton(
            onPressed: () => setState(() => _moreCrafts = true),
            child: Text(
              'More crafts (${others.length})',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
      ],
    );
  }

  static const _intentOptions = [
    ('work', 'Find work', 'Roles, casting and paid work in your craft'),
    (
      'hire',
      'Find people for a project',
      'Crew, cast and collaborators for something you are making',
    ),
    (
      'collab',
      'Join a collaboration',
      'Short films, music videos and passion projects',
    ),
    ('network', 'Grow my network', 'People in your craft and the work they do'),
    ('explore', 'Just exploring', 'Not looking right now'),
  ];

  /// "What brings you here?": up to three (`intent-list--multi`).
  Widget _intentStep() => _step(
    n: 2,
    image: 'search',
    title: 'What brings you here?',
    subtitle: _intents.length == 3
        ? '3 selected. Deselect one to change.'
        : 'Choose up to 3',
    hint: 'To continue, add what brings you here.',
    onContinue: _intents.isEmpty ? null : () => _go(_Stage.place),
    children: [
      for (final (i, (id, title, body)) in _intentOptions.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        () {
          final on = _intents.contains(id);
          final full = _intents.length == 3 && !on && id != 'explore';
          return Opacity(
            opacity: full ? 0.55 : 1,
            child: Semantics(
              checked: on,
              label: '$title. $body',
              excludeSemantics: true,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: TapDetector(
                  behavior: HitTestBehavior.opaque,
                  // "Just exploring" stands alone (`s_`).
                  onTap: () => setState(() {
                    if (on) {
                      _intents.remove(id);
                    } else if (id == 'explore') {
                      _intents
                        ..clear()
                        ..add(id);
                    } else {
                      _intents.remove('explore');
                      if (_intents.length < 3) _intents.add(id);
                    }
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 12, 42, 12),
                    decoration: BoxDecoration(
                      color: on ? AppColors.actionTint : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: on
                            ? AppColors.action
                            : AppColors.text.withValues(alpha: 0.14),
                        width: on ? 2 : 1,
                      ),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              body,
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.35,
                                color: AppColors.text2,
                              ),
                            ),
                          ],
                        ),
                        if (on)
                          Positioned(
                            right: -28,
                            top: 2,
                            child: Icon(
                              LucideIcons.check,
                              size: 18,
                              color: AppColors.action,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }(),
      ],
    ],
  );

  static const _cities = [
    'Hyderabad',
    'Mumbai',
    'Chennai',
    'Kochi',
    'Bengaluru',
    'Kolkata',
  ];

  Widget _placeStep() => _step(
    n: 3,
    image: 'valley',
    title: 'Where you work',
    subtitle: 'So productions near you, and in your languages, can find you.',
    hint: 'To continue, add where you are based.',
    onContinue: _city == null ? null : () => _go(_Stage.work),
    children: [
      const FieldLabel('Where are you based?'),
      AppField(
        controller: _cityText,
        hint: 'Your base city',
        textCapitalization: TextCapitalization.words,
        onChanged: (v) =>
            setState(() => _city = v.trim().isEmpty ? null : v.trim()),
      ),
      // Stack gap 16 plus `.chips--tight` 8.
      const SizedBox(height: 24),
      ChoicePills<String>(
        options: _cities,
        value: _city,
        label: (c) => c,
        onChanged: (c) => setState(() {
          _city = c;
          _cityText.text = c;
          // Fill languages from the city the first time (`z$`).
          if (_langs.isEmpty) {
            _langs.addAll(_cityLanguages[c] ?? const []);
          }
        }),
      ),
      const SizedBox(height: 16),
      const FieldLabel('Languages you work in'),
      const SizedBox(height: 24),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final l in languages.take(9))
            PillChip(
              label: l,
              bold: true,
              on: _langs.contains(l),
              onTap: () => setState(
                () => _langs.contains(l) ? _langs.remove(l) : _langs.add(l),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      // `.ob-toggle-row`
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Open to travel for work',
                style: TextStyle(fontSize: 15),
              ),
            ),
            AppToggle(
              value: _travel,
              onChanged: (v) => setState(() => _travel = v),
              label: 'Open to travel for work',
            ),
          ],
        ),
      ),
      // Only people looking for work or collaborations say when.
      if (_intents.contains('work') || _intents.contains('collab')) ...[
        const SizedBox(height: 16),
        const FieldLabel('When can you start?'),
        SegControl<bool>(
          options: const {true: 'Now', false: 'From a date'},
          value: _startNow,
          onChanged: (v) => setState(() {
            _startNow = v;
            if (v) _startFrom = null;
          }),
        ),
        if (!_startNow) ...[
          const SizedBox(height: 16),
          AppField(
            readOnly: true,
            hint: 'Choose a start date',
            controller: TextEditingController(
              text: _startFrom == null ? '' : Fmt.dayDate(_startFrom!),
            ),
            onTap: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: _startFrom ?? now.add(const Duration(days: 7)),
                firstDate: now,
                lastDate: now.add(const Duration(days: 365)),
                helpText: 'Open to work from',
              );
              if (d != null) setState(() => _startFrom = d);
            },
          ),
        ],
      ],
    ],
  );

  /// "Show your work" (`p_`): showreel, portfolio images and a work
  /// link, 20 apart.
  Widget _workStep() {
    final added =
        _reel != null ||
        _reelDraft != null ||
        _work.isNotEmpty ||
        _workLink.isNotEmpty;
    final work = craftWork(_craftId);
    Widget gap() => const SizedBox(height: 20);
    final reel = ReelField(
      reel: _reel,
      draft: _reelDraft,
      onReel: (r) => setState(() => _reel = r),
      onDraft: (r) => setState(() => _reelDraft = r),
      fill: true,
    );
    return _step(
      n: 4,
      image: 'moodboard',
      optional: true,
      title: 'Show your work',
      subtitle:
          'Add something that helps people understand what you do. Everything here is optional.',
      cta: added ? 'Finish' : 'Show me Art and Artist',
      onContinue: _finish,
      children: [
        if (work.reel != null)
          reel
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(top: 12),
                title: const Text(
                  'Showreel (optional)',
                  style: TextStyle(fontSize: 15),
                ),
                children: [reel],
              ),
            ),
          ),
        if (work.images != null) ...[
          gap(),
          if (_work.isEmpty)
            gap()
          else ...[
            GridView.count(
              crossAxisCount: 4,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final m in _work)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AppPhoto(m),
                  ),
              ],
            ),
            gap(),
          ],
          AppButton(
            'Add portfolio images',
            expand: true,
            variant: ButtonVariant.secondary,
            onTap: () async {
              final picked = await pickPhotos(context);
              if (picked.isNotEmpty) setState(() => _work.addAll(picked));
            },
          ),
        ],
        gap(),
        AppButton(
          _workLink.isEmpty ? 'Add work link' : 'Edit work link',
          expand: true,
          variant: ButtonVariant.secondary,
          onTap: _editWorkLink,
        ),
      ],
    );
  }

  static final _https = RegExp(r'^https://[^\s]+\.[^\s]+');

  void _editWorkLink() => _linkSheet(
    title: 'Work link',
    label: 'A project, sample or selected work',
    hint: 'https://',
    initial: _workLink,
    onDone: (v) => setState(() => _workLink = v),
  );

  void _linkSheet({
    required String title,
    required String label,
    required String hint,
    required String initial,
    required ValueChanged<String> onDone,
  }) {
    final ctl = TextEditingController(text: initial);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, set) => Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.gutter,
            0,
            AppSpace.gutter,
            16 + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              FieldLabel(label),
              AppField(
                controller: ctl,
                keyboardType: TextInputType.url,
                hint: hint,
                onChanged: (_) => set(() {}),
                errorText:
                    ctl.text.trim().isNotEmpty &&
                        !_https.hasMatch(ctl.text.trim())
                    ? 'Use a full web address starting with https://'
                    : null,
              ),
              const SizedBox(height: 16),
              AppButton(
                'Done',
                size: ButtonSize.l,
                onTap:
                    ctl.text.trim().isNotEmpty &&
                        !_https.hasMatch(ctl.text.trim())
                    ? null
                    : () {
                        onDone(ctl.text.trim());
                        Navigator.pop(sheet);
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Square-ish craft choice (`.craft-tile`).
class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: on ? AppColors.text : AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: on
                    ? AppColors.text
                    : AppColors.text.withValues(alpha: 0.14),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: on ? AppColors.surface : AppColors.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `position: sticky` for the step footer: it follows the content when
/// everything fits, and pins to the bottom once the content would scroll.
/// The choice comes from measured heights, so it never flips back and
/// forth.
class _StickyFooter extends StatefulWidget {
  const _StickyFooter({required this.content, required this.footer});

  final List<Widget> content;
  final Widget footer;

  @override
  State<_StickyFooter> createState() => _StickyFooterState();
}

class _StickyFooterState extends State<_StickyFooter> {
  final _contentKey = GlobalKey();
  final _footerKey = GlobalKey();
  bool _pinned = true;

  /// `.ob-body` gap 10 plus the footer's 6 top margin.
  static const _gap = 16.0;

  void _check(double height) {
    if (!mounted) return;
    final c = _contentKey.currentContext?.size?.height;
    final f = _footerKey.currentContext?.size?.height;
    if (c == null || f == null) return;
    final pinned = c + _gap + f > height + 0.5;
    if (pinned != _pinned) setState(() => _pinned = pinned);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _check(box.maxHeight),
        );
        final content = Column(
          key: _contentKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.content,
        );
        final footer = KeyedSubtree(key: _footerKey, child: widget.footer);
        if (_pinned) {
          return Column(
            children: [
              Expanded(child: SingleChildScrollView(child: content)),
              footer,
            ],
          );
        }
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              content,
              const SizedBox(height: _gap),
              footer,
            ],
          ),
        );
      },
    );
  }
}
