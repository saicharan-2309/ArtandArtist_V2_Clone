import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/e2e/backup.dart';
import '../../data/e2e/keys.dart';

/// "Back up your messages": a password that locks this phone's message
/// key, so a new phone can restore their chats. [first] when it's offered
/// after the key was made (with "Not now").
Future<void> showBackupSheet(BuildContext context, {bool first = false}) =>
    showAppSheet<void>(
      context,
      title: first ? 'Protect your messages' : 'Message backup',
      builder: (sheet) => _BackupForm(first: first),
    );

class _BackupForm extends StatefulWidget {
  const _BackupForm({required this.first});

  final bool first;

  @override
  State<_BackupForm> createState() => _BackupFormState();
}

class _BackupFormState extends State<_BackupForm> {
  final _password = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final password = _password.text;
    if (password.length < KeyBackup.minLength) {
      setState(
        () => _error = 'Use at least ${KeyBackup.minLength} characters.',
      );
      return;
    }
    if (password != _again.text) {
      setState(() => _error = "The two passwords don't match.");
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await MessageKeys.backUp(password);
      if (!mounted) return;
      Navigator.pop(context);
      showToast(context, 'Message backup is on');
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              "Couldn't save the backup. Check your connection and try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Your messages are end-to-end encrypted. Choose a password to back up the key that opens them, so a new phone can restore your chats.',
        style: AppText.body,
      ),
      const SizedBox(height: 10),
      Text(
        "Art and Artist never sees this password and can't reset it. If you forget it, your backup can't be opened.",
        style: AppText.meta,
      ),
      const SizedBox(height: 16),
      const FieldLabel('Backup password'),
      AppField(
        controller: _password,
        obscureText: true,
        textCapitalization: TextCapitalization.none,
        hint: 'At least ${KeyBackup.minLength} characters',
      ),
      const SizedBox(height: 12),
      const FieldLabel('Type it again'),
      AppField(
        controller: _again,
        obscureText: true,
        textCapitalization: TextCapitalization.none,
        errorText: _error,
      ),
      const SizedBox(height: 18),
      AppButton(
        'Turn on backup',
        size: ButtonSize.l,
        busy: _busy,
        onTap: _busy ? null : _save,
      ),
      if (widget.first) ...[
        const SizedBox(height: 8),
        AppButton(
          'Not now',
          size: ButtonSize.l,
          variant: ButtonVariant.plain,
          onTap: _busy ? null : () => Navigator.pop(context),
        ),
      ],
    ],
  );
}

/// On a new phone, before the app opens: the backup password brings the
/// message key back, so earlier chats can be read. Without it, they can
/// start fresh.
class RestoreMessagesScreen extends StatefulWidget {
  const RestoreMessagesScreen({
    required this.personId,
    required this.onDone,
    super.key,
  });

  final String personId;
  final VoidCallback onDone;

  @override
  State<RestoreMessagesScreen> createState() => _RestoreMessagesScreenState();
}

class _RestoreMessagesScreenState extends State<RestoreMessagesScreen> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (await MessageKeys.restore(widget.personId, _password.text)) {
        widget.onDone();
        return;
      }
      if (mounted) {
        setState(() => _error = "That password didn't open your backup.");
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              "Couldn't reach Art and Artist. Check your connection and try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startFresh() async {
    final sure = await showAppSheet<bool>(
      context,
      title: 'Start without your backup?',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Messages sent to you before today won't open on this phone, and no one can recover them. People you message will see that your security code changed.",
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
            'Try my password again',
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
      widget.onDone();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              "Couldn't reach Art and Artist. Check your connection and try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
          Text('Restore your messages', style: AppText.sectionTitle),
          const SizedBox(height: 10),
          Text(
            'Your messages are end-to-end encrypted. Enter your backup password to open them on this phone.',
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
            'Forgot it? Start fresh',
            size: ButtonSize.l,
            variant: ButtonVariant.plain,
            onTap: _busy ? null : _startFresh,
          ),
        ],
      ),
    ),
  );
}
