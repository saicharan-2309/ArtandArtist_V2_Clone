import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/media_pick.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../profile/edit_profile_screen.dart'
    show crafts, languages, viewerCraftsProvider;
import '../../data/profiles.dart';
import '../profile/profile_data.dart';
import '../profile/profile_fields.dart';
import '../settings/legal.dart';
import 'entry_state.dart';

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

/// Accounts the simulated Apple and Google sign-in offers (`y_`).
const _providerAccounts = {
  'apple': [
    ('Kiran Varma', 'k3n8w@privaterelay.appleid.com', true),
    ('Nila Varghese', 'x7p2k@privaterelay.appleid.com', false),
  ],
  'google': [
    ('Kiran Varma', 'kiran.varma@gmail.com', true),
    ('Nila Varghese', 'nila.varghese@gmail.com', false),
  ],
};

/// The email that already has an account in this build.
const _knownEmail = 'kiran@example.com';

String _img(String name) => 'assets/images/brand/entry/$name.jpg';

/// First run: a short intro, sign-in, the agreement, then four setup steps.
class EntryFlow extends ConsumerStatefulWidget {
  const EntryFlow({this.skipIntro = false, super.key});

  /// Returning visitors (after signing out) start at the welcome screen.
  final bool skipIntro;

  @override
  ConsumerState<EntryFlow> createState() => _EntryFlowState();
}

class _EntryFlowState extends ConsumerState<EntryFlow> {
  late _Stage _stage = widget.skipIntro ? _Stage.welcome : _Stage.intro;
  int _slide = 0;

  // Collected answers.
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  bool _terms = false;
  bool _adult = false;
  bool _productEmails = false;
  String? _craft;
  bool _moreCrafts = false;
  final Set<String> _intents = {};
  String? _city;
  final Set<String> _langs = {};
  bool _travel = true;
  bool _startNow = true;
  DateTime? _startFrom;
  late final _cityText = TextEditingController();

  // "Show your work": optional, kept on this device for now.
  String? _reelLink;
  String? _reelFile;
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

  /// An existing account: straight in (`Zr`).
  void _welcomeBack() {
    final name = ref.read(catalogProvider).viewer.name.split(' ').first;
    ref.read(onboardedProvider.notifier).finish();
    showToast(context, 'Welcome back, $name');
  }

  /// After the provider or the email code (`ji`).
  void _identified({required bool known, required String label, String? name}) {
    if (known) return _welcomeBack();
    if (_signingIn) {
      setState(() => _notFound = label);
      return _go(_Stage.notFound);
    }
    if (name != null && _name.text.isEmpty) _name.text = name;
    _go(_Stage.consent);
  }

  /// "Choose an account" / "Sign in with Apple" (`j_`).
  void _pickAccount(String kind) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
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
            for (final (name, email, known) in _providerAccounts[kind]!)
              Pressable(
                semanticLabel: name,
                onTap: () {
                  Navigator.pop(sheet);
                  _identified(known: known, label: email, name: name);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.fill,
                        child: Text(
                          name[0],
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
                              name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              kind == 'apple' ? 'Hide my email' : email,
                              style: AppText.meta,
                            ),
                            Text(
                              known
                                  ? 'Has an account'
                                  : 'New to Art and Artist',
                              style: AppText.small,
                            ),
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
    for (final c in [_email, _code, _name, _cityText]) {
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
    if (_stage == _Stage.consent) return _go(_Stage.welcome);
    if (i > 1) _go(order[i - 1]);
  }

  void _finish() {
    final c = ref.read(catalogProvider);
    final base = ref.read(profilePersonProvider(c.viewer.id));
    ref
        .read(viewerProfileProvider.notifier)
        .save(
          person: base.copyWith(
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
            openToTravel: _travel,
            featured: [
              if (_workLink.isNotEmpty)
                FeaturedWork.external('w-onboard', 'Selected work', _workLink),
              ...edit.featured,
            ],
            reelDraft: () => _reelFile == null
                ? edit.reelDraft
                : Reel(
                    'Showreel',
                    const Media('covers/neela'),
                    '',
                    file: _reelFile,
                  ),
          ),
        );
    if (_reelLink != null) {
      final extra = ref.read(profileExtraProvider(c.viewer.id));
      ref
          .read(viewerExtraProvider.notifier)
          .set(
            extra.copyWith(
              reel: Reel(
                'Showreel',
                extra.reel?.cover ?? const Media('covers/neela'),
                extra.reel?.duration ?? '',
                url: _reelLink,
              ),
            ),
          );
    }
    ref.read(onboardedProvider.notifier).finish();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: KeyedSubtree(
          key: ValueKey('$_stage$_slide'),
          child: switch (_stage) {
            _Stage.intro => _intro(),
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

  Widget _intro() {
    final (img, title, body, chip) = _slides[_slide];
    final last = _slide == _slides.length - 1;
    final pad = MediaQuery.paddingOf(context);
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
            Image.asset(_img(img), fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.45, 0.68, 1],
                  colors: [
                    Color(0x00111111),
                    Color(0xE6111111),
                    Color(0xFF111111),
                  ],
                ),
              ),
            ),
            Positioned(
              top: pad.top + 12,
              right: 16,
              child: _pillButton('Skip', () => _go(_Stage.welcome)),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: pad.bottom + 24,
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: Color(0xDBFFFFFF),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x26FFFFFF),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.check,
                          size: 14,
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
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _slides.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: i == _slide ? 22 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == _slide
                                ? Colors.white
                                : const Color(0x66FFFFFF),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 28),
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
    );
  }

  Widget _pillButton(String label, VoidCallback onTap) => Pressable(
    semanticLabel: label,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0x40FFFFFF),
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

  Widget _welcome() {
    final pad = MediaQuery.paddingOf(context);
    final h = MediaQuery.sizeOf(context).height;
    Widget option(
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
          color: dark ? Colors.black : AppColors.bg,
          borderRadius: BorderRadius.circular(16),
          border: dark
              ? null
              : Border.all(color: AppColors.fillStrong, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: dark ? Colors.white : AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );

    void provider(String kind) {
      _signingIn = false;
      _pickAccount(kind);
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: h * 0.52,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(_img('chair'), fit: BoxFit.cover),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.55, 1],
                        colors: [Color(0x00F3F3F5), AppColors.bg],
                      ),
                    ),
                  ),
                  Positioned(
                    top: pad.top + 14,
                    left: 24,
                    child: Image.asset(
                      'assets/images/brand/logo.png',
                      width: 30,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, pad.bottom + 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Where film people find each other and build a record of their work.',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 22),
                  option(
                    'Continue with Apple',
                    const Icon(Icons.apple, color: Colors.white, size: 22),
                    dark: true,
                    onTap: () => provider('apple'),
                  ),
                  const SizedBox(height: 12),
                  option(
                    'Continue with Google',
                    const Text(
                      'G',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF4285F4),
                      ),
                    ),
                    onTap: () => provider('google'),
                  ),
                  const SizedBox(height: 12),
                  option(
                    'Continue with email',
                    const Icon(LucideIcons.mail, size: 20),
                    onTap: () {
                      _signingIn = false;
                      _go(_Stage.email);
                    },
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: GestureDetector(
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
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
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
                            '  ·  ',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.text2,
                            ),
                          ),
                        GestureDetector(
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

  Widget _plainPage({required String title, required List<Widget> children}) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Back',
                padding: EdgeInsets.zero,
                icon: const Icon(LucideIcons.chevronLeft, size: 26),
                onPressed: _back,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }

  bool get _emailOk =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());

  Widget _emailPage() => _plainPage(
    title: 'Continue with email',
    children: [
      const FieldLabel('Email'),
      AppField(
        controller: _email,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        textCapitalization: TextCapitalization.none,
        hint: 'you@example.com',
      ),
      const SizedBox(height: 10),
      Text(
        "We'll send you a 6-digit code. No password needed.",
        style: TextStyle(fontSize: 15, color: AppColors.text2),
      ),
      const SizedBox(height: 24),
      AppButton(
        'Continue',
        size: ButtonSize.l,
        expand: true,
        onTap: _emailOk ? () => _go(_Stage.code) : null,
      ),
    ],
  );

  String? _codeError;

  Widget _codePage() => _plainPage(
    title: 'Check your email',
    children: [
      Text(
        'Enter the 6-digit code for ${_email.text.trim()}.',
        style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.fill,
          borderRadius: BorderRadius.circular(AppRadii.m),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Text.rich(
                TextSpan(
                  text:
                      'This is a test version, so no email is sent. Use this code: ',
                  children: [
                    TextSpan(
                      text: '246 810',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                style: TextStyle(fontSize: 14, height: 1.4),
              ),
            ),
            AppButton(
              'Use code',
              size: ButtonSize.s,
              variant: ButtonVariant.outline,
              onTap: () => _code.text = _testCode,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      AppField(
        controller: _code,
        keyboardType: TextInputType.number,
        maxLength: 6,
        hint: '••••••',
      ),
      if (_codeError != null)
        Text(
          _codeError!,
          style: TextStyle(fontSize: 14, color: AppColors.danger),
        ),
      const SizedBox(height: 12),
      AppButton(
        'Verify',
        size: ButtonSize.l,
        expand: true,
        onTap: _code.text.length == 6
            ? () {
                if (_code.text == _testCode) {
                  _codeError = null;
                  final email = _email.text.trim().toLowerCase();
                  _identified(known: email == _knownEmail, label: email);
                } else {
                  setState(
                    () => _codeError =
                        "That code didn't match. Check it and try again.",
                  );
                }
              }
            : null,
      ),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          if (_resendIn > 0)
            Text(
              'Resend code in ${_resendIn}s',
              style: TextStyle(fontSize: 14, color: AppColors.text2),
            )
          else
            GestureDetector(
              onTap: () {
                _startResend();
                _code.clear();
                setState(() => _codeError = null);
              },
              child: Text(
                'Resend code',
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.text,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          Text('  ·  ', style: TextStyle(fontSize: 14, color: AppColors.text2)),
          GestureDetector(
            onTap: () => _go(_signingIn ? _Stage.signin : _Stage.email),
            child: Text(
              'Change email',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.text,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ),
    ],
  );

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
        color: dark ? Colors.black : AppColors.bg,
        borderRadius: BorderRadius.circular(16),
        border: dark
            ? null
            : Border.all(color: AppColors.fillStrong, width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          icon,
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: dark ? Colors.white : AppColors.text,
            ),
          ),
        ],
      ),
    ),
  );

  /// "Sign in": Apple, Google, or an email code (`w_`).
  Widget _signInPage() => _plainPage(
    title: 'Sign in',
    children: [
      Text(
        'Welcome back. Use the way you joined.',
        style: TextStyle(fontSize: 16, color: AppColors.text2),
      ),
      const SizedBox(height: 20),
      _providerButton(
        'Continue with Apple',
        const Icon(Icons.apple, color: Colors.white, size: 22),
        dark: true,
        onTap: () => _pickAccount('apple'),
      ),
      const SizedBox(height: 12),
      _providerButton(
        'Continue with Google',
        const Text(
          'G',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xFF4285F4),
          ),
        ),
        onTap: () => _pickAccount('google'),
      ),
      const SizedBox(height: 16),
      Center(
        child: Text(
          'or',
          style: TextStyle(fontSize: 14, color: AppColors.text2),
        ),
      ),
      const SizedBox(height: 8),
      const FieldLabel('Email'),
      AppField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        textCapitalization: TextCapitalization.none,
        hint: 'you@example.com',
      ),
      const SizedBox(height: 10),
      Text(
        "We'll send you a 6-digit code. No password needed.",
        style: TextStyle(fontSize: 15, color: AppColors.text2),
      ),
      const SizedBox(height: 24),
      AppButton(
        'Continue',
        size: ButtonSize.l,
        expand: true,
        onTap: _emailOk ? () => _go(_Stage.code) : null,
      ),
    ],
  );

  /// Signing in with an identity that has no account (`notfound`).
  Widget _notFoundPage() => _plainPage(
    title: 'No account yet',
    children: [
      Text.rich(
        TextSpan(
          text: "We couldn't find an Art and Artist account for ",
          children: [
            TextSpan(
              text: _notFound,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const TextSpan(text: '. Nothing was created.'),
          ],
        ),
        style: const TextStyle(fontSize: 17, height: 1.4),
      ),
      const SizedBox(height: 10),
      Text(
        "If you've used Art and Artist before, try the way you signed up the first time: Apple, Google or another email.",
        style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
      ),
      const SizedBox(height: 24),
      AppButton(
        'Create an account',
        size: ButtonSize.l,
        expand: true,
        onTap: () {
          _signingIn = false;
          _go(_Stage.consent);
        },
      ),
      const SizedBox(height: 10),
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

  Widget _consentPage() {
    Widget know(IconData icon, String title, String body, LegalDoc doc) =>
        InkWell(
          onTap: () => openLegal(context, doc),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.fill,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 18),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: AppColors.text2,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  LucideIcons.chevronRight,
                  size: 18,
                  color: AppColors.text2,
                ),
              ],
            ),
          ),
        );

    Widget check(bool value, ValueChanged<bool> onChanged, Widget label) =>
        InkWell(
          onTap: () => onChanged(!value),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: value ? AppColors.action : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: value ? AppColors.action : AppColors.text3,
                      width: 1.5,
                    ),
                  ),
                  child: value
                      ? const Icon(
                          LucideIcons.check,
                          size: 16,
                          color: Colors.white,
                        )
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(child: label),
              ],
            ),
          ),
        );

    final missing = [
      if (!_terms) 'agreement to the Terms',
      if (!_adult) "confirmation that you're 18 or older",
    ];

    return _plainPage(
      title: 'Before you join',
      children: [
        Text(
          'A few things to know about how Art and Artist works.',
          style: TextStyle(fontSize: 16, height: 1.4, color: AppColors.text2),
        ),
        const SizedBox(height: 20),
        const Text(
          'What to know',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        know(
          LucideIcons.badgeCheck,
          'Your work and credits',
          'Credits come from productions. You accept or correct them.',
          LegalDoc.terms,
        ),
        Divider(height: 1, color: AppColors.line),
        know(
          LucideIcons.lock,
          'Your privacy',
          'Your phone number is never public. We never sell personal data.',
          LegalDoc.privacy,
        ),
        Divider(height: 1, color: AppColors.line),
        know(
          LucideIcons.users,
          'How people treat each other',
          'Real identities, honest roles, no fees to apply or audition.',
          LegalDoc.guidelines,
        ),
        const SizedBox(height: 20),
        const Text(
          'To join, confirm · Required',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        check(
          _terms,
          (v) => setState(() => _terms = v),
          const Text(
            'I agree to the Terms of Service and have read the Privacy Policy',
            style: TextStyle(fontSize: 16, height: 1.4),
          ),
        ),
        check(
          _adult,
          (v) => setState(() => _adult = v),
          const Text("I'm 18 or older", style: TextStyle(fontSize: 16)),
        ),
        Divider(height: 24, color: AppColors.line),
        SwitchRow(
          grouped: true,
          label: 'Product emails · optional',
          detail:
              'Occasional emails about new features. Off unless you turn it on.',
          value: _productEmails,
          onChanged: (v) => setState(() => _productEmails = v),
        ),
        const SizedBox(height: 16),
        AppButton(
          'Agree and continue',
          size: ButtonSize.l,
          expand: true,
          onTap: missing.isEmpty ? () => _go(_Stage.about) : null,
        ),
        if (missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'To continue, add ${missing.join(' and ')}.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: AppColors.text2),
            ),
          ),
      ],
    );
  }

  // ── Setup steps ─────────────────────────────────────────────────────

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
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                SizedBox(
                  height: 260 + pad.top,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(_img(image), fit: BoxFit.cover),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.55, 1],
                            colors: [Color(0x00F3F3F5), AppColors.bg],
                          ),
                        ),
                      ),
                      Positioned(
                        top: pad.top + 8,
                        left: 16,
                        child: Pressable(
                          semanticLabel: 'Back',
                          onTap: _back,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: Color(0xF0FFFFFF),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              LucideIcons.chevronLeft,
                              size: 22,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                      if (optional)
                        Positioned(
                          top: pad.top + 8,
                          right: 16,
                          child: Pressable(
                            semanticLabel: 'Skip for now',
                            onTap: _finish,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xF0FFFFFF),
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: const Text(
                                'Skip for now',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 24,
                        right: 24,
                        bottom: 0,
                        child: Row(
                          children: [
                            for (var i = 1; i <= 4; i++) ...[
                              if (i > 1) const SizedBox(width: 5),
                              Expanded(
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: i <= n
                                        ? AppColors.text
                                        : AppColors.fillStrong,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Step $n of 4',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text2,
                            ),
                          ),
                          if (optional) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.fill,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: Text(
                                'Optional',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.text2,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.4,
                          color: AppColors.text2,
                        ),
                      ),
                      const SizedBox(height: 20),
                      ...children,
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, pad.bottom + 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppButton(
                  cta,
                  size: ButtonSize.l,
                  expand: true,
                  onTap: onContinue,
                ),
                if (onContinue == null && hint != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: AppColors.text2),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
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
      hint: 'To continue, add your name and your main craft.',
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
                  name.isEmpty ? 'Y' : name[0].toUpperCase(),
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text2,
                  ),
                ),
              ),
            const SizedBox(width: 16),
            TextButton.icon(
              onPressed: () async {
                final m = await pickPhoto(context, title: 'Your photo');
                if (m != null) setState(() => _photo = m);
              },
              icon: Icon(LucideIcons.camera, size: 18, color: AppColors.text),
              label: Text(
                'Add a photo (optional)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const FieldLabel('Your name'),
        AppField(
          controller: _name,
          hint: 'As it appears in credits',
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 20),
        const FieldLabel('Your main craft'),
        GridView.count(
          crossAxisCount: 3,
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.9,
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

  Widget _intentStep() => _step(
    n: 2,
    image: 'search',
    title: 'What brings you here?',
    subtitle: 'Choose up to 3',
    hint: 'To continue, add what brings you here.',
    onContinue: _intents.isEmpty ? null : () => _go(_Stage.place),
    children: [
      for (final (id, title, body) in _intentOptions)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Pressable(
            scale: 0.98,
            semanticLabel: title,
            onTap: () => setState(() {
              if (_intents.contains(id)) {
                _intents.remove(id);
              } else if (_intents.length < 3) {
                _intents.add(id);
              }
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: _intents.contains(id)
                    ? AppColors.actionTint
                    : AppColors.bg,
                borderRadius: BorderRadius.circular(AppRadii.m),
                border: Border.all(
                  color: _intents.contains(id)
                      ? AppColors.action
                      : AppColors.fillStrong,
                  width: _intents.contains(id) ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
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
            ),
          ),
        ),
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
      const SizedBox(height: 10),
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
      const SizedBox(height: 22),
      const FieldLabel('Languages you work in'),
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
      const SizedBox(height: 18),
      SwitchRow(
        label: 'Open to travel for work',
        value: _travel,
        onChanged: (v) => setState(() => _travel = v),
      ),
      // Only people looking for work or collaborations say when.
      if (_intents.contains('work') || _intents.contains('collab')) ...[
        const SizedBox(height: 22),
        const FieldLabel('When can you start?'),
        Row(
          children: [
            PillChip(
              label: 'Now',
              bold: true,
              on: _startNow,
              onTap: () => setState(() => _startNow = true),
            ),
            const SizedBox(width: 8),
            PillChip(
              label: 'From a date',
              bold: true,
              on: !_startNow,
              onTap: () => setState(() => _startNow = false),
            ),
          ],
        ),
        if (!_startNow) ...[
          const SizedBox(height: 12),
          AppButton(
            _startFrom == null
                ? 'Choose a start date'
                : 'From ${_startFrom!.day}/${_startFrom!.month}/${_startFrom!.year}',
            icon: LucideIcons.calendar,
            variant: ButtonVariant.outline,
            onTap: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: _startFrom ?? now.add(const Duration(days: 7)),
                firstDate: now,
                lastDate: now.add(const Duration(days: 365)),
              );
              if (d != null) setState(() => _startFrom = d);
            },
          ),
        ],
      ],
    ],
  );

  Widget _workStep() {
    final added =
        _reelLink != null ||
        _reelFile != null ||
        _work.isNotEmpty ||
        _workLink.isNotEmpty;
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
        AppButton(
          _reelLink != null || _reelFile != null
              ? 'Showreel added'
              : '+ Add showreel',
          icon: _reelLink != null || _reelFile != null
              ? LucideIcons.check
              : null,
          size: ButtonSize.l,
          expand: true,
          variant: ButtonVariant.outline,
          onTap: _addReel,
        ),
        const SizedBox(height: 12),
        if (_work.isNotEmpty) ...[
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _work.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.s),
                child: SizedBox.square(
                  dimension: 76,
                  child: AppPhoto(_work[i]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        AppButton(
          'Add portfolio images',
          size: ButtonSize.l,
          expand: true,
          variant: ButtonVariant.outline,
          onTap: () async {
            final picked = await pickPhotos(context);
            if (picked.isNotEmpty) setState(() => _work.addAll(picked));
          },
        ),
        const SizedBox(height: 12),
        AppButton(
          _workLink.isEmpty ? 'Add work link' : 'Edit work link',
          size: ButtonSize.l,
          expand: true,
          variant: ButtonVariant.outline,
          onTap: _editWorkLink,
        ),
      ],
    );
  }

  static final _https = RegExp(r'^https://[^\s]+\.[^\s]+');

  void _addReel() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(LucideIcons.upload),
            title: const Text('Upload video'),
            subtitle: const Text('Choose a video from your device'),
            onTap: () async {
              Navigator.pop(sheet);
              final path = await pickVideoFile(context);
              if (path != null) setState(() => _reelFile = path);
            },
          ),
          ListTile(
            leading: const Icon(LucideIcons.link),
            title: const Text('Add video link'),
            subtitle: const Text('YouTube or Vimeo'),
            onTap: () {
              Navigator.pop(sheet);
              _linkSheet(
                title: 'Showreel',
                label: 'Video link',
                hint: 'YouTube or Vimeo',
                initial: _reelLink ?? '',
                onDone: (v) => setState(() => _reelLink = v.isEmpty ? null : v),
              );
            },
          ),
        ],
      ),
    ),
  );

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
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: on ? AppColors.action : AppColors.bg,
            borderRadius: BorderRadius.circular(AppRadii.m),
            border: Border.all(
              color: on ? AppColors.action : AppColors.fillStrong,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: on ? Colors.white : AppColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
