import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/e2e/keys.dart';

const _offline =
    "Couldn't reach Art and Artist. Check your connection and try again.";

const _codeStyle = TextStyle(
  fontSize: 32,
  fontWeight: FontWeight.w600,
  letterSpacing: 2,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// Before the app opens on a phone without the person's message key: the
/// key comes from one of their other phones (approved there) or from the
/// backup password. With neither, they can start fresh.
class OpenMessagesScreen extends StatefulWidget {
  const OpenMessagesScreen({
    required this.personId,
    required this.onDone,
    super.key,
  });

  final String personId;
  final VoidCallback onDone;

  @override
  State<OpenMessagesScreen> createState() => _OpenMessagesScreenState();
}

class _OpenMessagesScreenState extends State<OpenMessagesScreen> {
  final _password = TextEditingController();
  bool _busy = false;
  bool _usePassword = false;
  bool _hasBackup = false;
  bool _declined = false;
  bool _checking = false;
  String? _error;
  KeyLink? _link;
  String? _code;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _ask();
    MessageKeys.hasBackup(widget.personId).then((b) {
      if (mounted) setState(() => _hasBackup = b);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _poll?.cancel();
    _password.dispose();
    super.dispose();
  }

  /// Asks the other phones, then checks for an answer every few seconds.
  Future<void> _ask() async {
    _poll?.cancel();
    setState(() {
      _declined = false;
      _error = null;
      _link = null;
      _code = null;
    });
    try {
      final link = await MessageKeys.requestLink(widget.personId);
      final code = await link.code();
      if (!mounted) return;
      setState(() {
        _link = link;
        _code = code;
      });
      _poll = Timer.periodic(const Duration(seconds: 3), (_) => _check());
    } catch (_) {
      if (mounted) setState(() => _error = _offline);
    }
  }

  Future<void> _check() async {
    final link = _link;
    if (link == null || _checking) return;
    _checking = true;
    try {
      switch (await MessageKeys.checkLink(widget.personId, link)) {
        case LinkAnswer.approved:
          _done();
        case LinkAnswer.declined:
          _poll?.cancel();
          if (mounted) setState(() => _declined = true);
        case LinkAnswer.waiting:
      }
    } catch (_) {
      // A dropped connection: the next check tries again.
    } finally {
      _checking = false;
    }
  }

  void _done() {
    _poll?.cancel();
    widget.onDone();
  }

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (await MessageKeys.restore(widget.personId, _password.text)) {
        _done();
        return;
      }
      if (mounted) {
        setState(() => _error = "That password didn't open your backup.");
      }
    } catch (_) {
      if (mounted) setState(() => _error = _offline);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startFresh() async {
    final sure = await showAppSheet<bool>(
      context,
      title: 'Start fresh on this phone?',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Messages sent to you before now won't open on this phone, and no one can recover them. Your other phones will ask to be allowed from this one, and people you message will see that your security code changed.",
            style: AppText.body,
          ),
          const SizedBox(height: 18),
          AppButton(
            'Start fresh',
            size: ButtonSize.l,
            variant: ButtonVariant.solidDanger,
            onTap: () => Navigator.pop(sheet, true),
          ),
          const SizedBox(height: 8),
          AppButton(
            'Go back',
            size: ButtonSize.l,
            variant: ButtonVariant.plain,
            onTap: () => Navigator.pop(sheet, false),
          ),
        ],
      ),
    );
    if (sure != true) return;
    setState(() => _busy = true);
    try {
      await MessageKeys.startFresh(widget.personId);
      _done();
    } catch (_) {
      if (mounted) setState(() => _error = _offline);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _fromPhone() => [
    Text(
      _declined
          ? 'Your other phone said no, so this phone can’t read your messages yet.'
          : 'Open Art and Artist on a phone where you’re already signed in, and allow this one. Updating the app there lets your messages open everywhere by themselves.',
      style: AppText.body,
    ),
    const SizedBox(height: 24),
    if (_declined)
      AppButton('Ask again', size: ButtonSize.l, onTap: _ask)
    else if (_code != null) ...[
      Text(
        'Your other phone will show this code',
        textAlign: TextAlign.center,
        style: AppText.meta,
      ),
      const SizedBox(height: 6),
      Text(_code!, textAlign: TextAlign.center, style: _codeStyle),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.text2,
            ),
          ),
          const SizedBox(width: 10),
          Text('Waiting for your other phone', style: AppText.meta),
        ],
      ),
    ] else if (_error != null) ...[
      Text(_error!, style: AppText.meta),
      const SizedBox(height: 12),
      AppButton('Try again', size: ButtonSize.l, onTap: _ask),
    ] else
      const Center(child: CircularProgressIndicator.adaptive()),
    const SizedBox(height: 28),
    if (_hasBackup)
      AppButton(
        'Use my backup password instead',
        size: ButtonSize.l,
        variant: ButtonVariant.outline,
        onTap: () => setState(() {
          _usePassword = true;
          _error = null;
        }),
      ),
  ];

  List<Widget> _fromBackup() => [
    Text(
      'Enter your backup password to open your messages on this phone.',
      style: AppText.body,
    ),
    const SizedBox(height: 22),
    const FieldLabel('Backup password'),
    AppField(
      controller: _password,
      obscureText: true,
      autofocus: true,
      textCapitalization: TextCapitalization.none,
      errorText: _error,
    ),
    const SizedBox(height: 18),
    AppButton(
      'Restore',
      size: ButtonSize.l,
      busy: _busy,
      onTap: _busy ? null : _restore,
    ),
    const SizedBox(height: 8),
    AppButton(
      'Allow from my other phone instead',
      size: ButtonSize.l,
      variant: ButtonVariant.outline,
      onTap: _busy
          ? null
          : () => setState(() {
              _usePassword = false;
              _error = null;
            }),
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.gutter,
          48,
          AppSpace.gutter,
          24,
        ),
        children: [
          Icon(LucideIcons.lockKeyhole, size: 40, color: AppColors.text),
          const SizedBox(height: 20),
          Text('Open your messages here', style: AppText.sectionTitle),
          const SizedBox(height: 10),
          ...(_usePassword ? _fromBackup() : _fromPhone()),
          const SizedBox(height: 8),
          AppButton(
            'No other phone? Start fresh',
            size: ButtonSize.l,
            variant: ButtonVariant.plain,
            onTap: _busy ? null : _startFresh,
          ),
        ],
      ),
    ),
  );
}

/// On a phone with the key: another phone of theirs asks for it.
Future<void> showLinkApprovalSheet(BuildContext context, KeyLink link) async {
  final code = await link.code();
  if (!context.mounted) return;
  final what = link.deviceName.isEmpty ? 'phone' : link.deviceName;
  await showAppSheet<void>(
    context,
    title: 'Allow your new $what?',
    builder: (sheet) => _LinkApproval(link: link, code: code, what: what),
  );
}

class _LinkApproval extends StatefulWidget {
  const _LinkApproval({
    required this.link,
    required this.code,
    required this.what,
  });

  final KeyLink link;
  final String code;
  final String what;

  @override
  State<_LinkApproval> createState() => _LinkApprovalState();
}

class _LinkApprovalState extends State<_LinkApproval> {
  bool _busy = false;
  String? _error;

  Future<void> _answer(bool allow) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (allow) {
        await MessageKeys.approveLink(widget.link);
      } else {
        await MessageKeys.declineLink(widget.link);
      }
      if (!mounted) return;
      Navigator.pop(context);
      showToast(
        context,
        allow
            ? 'Your ${widget.what} can read your messages now'
            : 'That phone can’t read your messages',
      );
    } catch (_) {
      if (mounted) setState(() => _error = _offline);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'A new ${widget.what} signed in to your account and wants to read your messages. Allow it only if it’s yours and shows this code:',
        style: AppText.body,
      ),
      const SizedBox(height: 14),
      Text(widget.code, textAlign: TextAlign.center, style: _codeStyle),
      if (_error != null) ...[
        const SizedBox(height: 10),
        Text(_error!, style: AppText.meta),
      ],
      const SizedBox(height: 18),
      AppButton(
        'Allow',
        size: ButtonSize.l,
        busy: _busy,
        onTap: _busy ? null : () => _answer(true),
      ),
      const SizedBox(height: 8),
      AppButton(
        'This isn’t me',
        size: ButtonSize.l,
        variant: ButtonVariant.plain,
        onTap: _busy ? null : () => _answer(false),
      ),
    ],
  );
}
