import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/personal.dart';

/// A house's invitation to join its team (from a notification): the person
/// joins or declines. Joining is theirs to choose; until then they aren't
/// on the team.
Future<void> showHouseInviteSheet(
  BuildContext context, {
  required String inviteId,
  required String houseId,
  required String houseName,
}) => showAppSheet<void>(
  context,
  title: 'Join $houseName?',
  builder: (sheet) =>
      _InviteBody(inviteId: inviteId, houseId: houseId, houseName: houseName),
);

final _inviteProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, String>(
      (ref, id) => Supabase.instance.client
          .from('house_invites')
          .select('title, can_issue_credits, status')
          .eq('id', id)
          .maybeSingle(),
    );

class _InviteBody extends ConsumerStatefulWidget {
  const _InviteBody({
    required this.inviteId,
    required this.houseId,
    required this.houseName,
  });

  final String inviteId;
  final String houseId;
  final String houseName;

  @override
  ConsumerState<_InviteBody> createState() => _InviteBodyState();
}

class _InviteBodyState extends ConsumerState<_InviteBody> {
  bool _busy = false;

  Future<void> _answer(bool join) async {
    setState(() => _busy = true);
    final db = Supabase.instance.client;
    final navigator = Navigator.of(context);
    try {
      await db.rpc<dynamic>(
        join ? 'accept_house_invite' : 'decline_house_invite',
        params: {'invite': widget.inviteId},
      );
      // Their houses change: reload their own data.
      final me = ref.read(catalogProvider).viewer.id;
      final fresh = await ref.refresh(dbPersonalProvider(me).future);
      ref.read(personalProvider.notifier).set(fresh);
      ref.invalidate(houseTeamProvider(widget.houseId));
      if (!mounted) return;
      // The toast sits on the app's overlay, so it stays as the sheet closes.
      showToast(
        context,
        join ? "You've joined ${widget.houseName}" : 'Invitation declined',
      );
      navigator.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, "That didn't work. Try again.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = ref.watch(_inviteProvider(widget.inviteId));
    final row = invite.value;
    final open = row?['status'] == 'pending';
    final title = (row?['title'] as String?)?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            PartyAvatar(widget.houseId, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                widget.houseName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (invite.isLoading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator.adaptive()),
          )
        else if (!open)
          Text(
            row == null
                ? 'This invitation is no longer available.'
                : switch (row['status']) {
                    'accepted' => "You've already joined.",
                    'declined' => 'You declined this invitation.',
                    _ => 'The house withdrew this invitation.',
                  },
            style: AppText.meta,
          )
        else ...[
          Text(
            [
              '${widget.houseName} invited you to join its team'
                  '${title.isEmpty ? '' : ' as $title'}.',
              'Joining lets you act for the house: post its roles, message '
                  'for it and see its team.',
              if (row?['can_issue_credits'] == true)
                'You could also credit people on its projects.',
            ].join(' '),
            style: AppText.meta,
          ),
          const SizedBox(height: 20),
          AppButton(
            'Join the team',
            size: ButtonSize.l,
            expand: true,
            onTap: _busy ? null : () => _answer(true),
          ),
          const SizedBox(height: 8),
          AppButton(
            'Decline',
            variant: ButtonVariant.plain,
            onTap: _busy ? null : () => _answer(false),
          ),
        ],
      ],
    );
  }
}
