import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/form_bits.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../house/house_invite_sheet.dart';
import '../house/house_routes.dart';
import '../inbox/inbox_sheets.dart';
import 'notifications_data.dart';
import '../../shell/desktop.dart' show MouseDrag;
import '../../core/widgets/key_tap.dart';

/// New, earlier and network activity in one tall sheet (`notifications`).
Future<void> showNotificationsSheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'Notifications',
  tall: true,
  builder: (_) => _Body(outer: context),
);

/// Yours, a house's, or all (`PO`): chips appear once a house you act
/// for has notifications.
class _Body extends ConsumerStatefulWidget {
  const _Body({required this.outer});

  final BuildContext outer;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  late String _who = ref.read(actingProvider);

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final everything = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadIdsProvider);
    String side(AppNotification n) => n.forId ?? 'self';
    final houses = [
      for (final m in ref.watch(membershipsProvider))
        if (everything.any((n) => n.forId == m.orgId)) m.orgId,
    ];
    final whos = ['self', ...houses];
    final shown = everything
        .where((n) => !n.network && (_who == 'all' || side(n) == _who))
        .toList();
    final fresh = shown.where((n) => unread.contains(n.id)).toList();
    final earlier = shown.where((n) => !unread.contains(n.id)).toList();
    final network = _who == 'self' || _who == 'all'
        ? everything.where((n) => n.network).toList()
        : const <AppNotification>[];
    int newFor(String w) => everything
        .where(
          (n) =>
              !n.network &&
              unread.contains(n.id) &&
              (w == 'all' || side(n) == w),
        )
        .length;
    String label(String w) => switch (w) {
      'all' => 'All',
      'self' => 'You',
      _ => c.org(w).name,
    };
    final elsewhere = whos.where((w) => w != _who && newFor(w) > 0).firstOrNull;

    void open(AppNotification n) {
      ref.read(unreadIdsProvider.notifier).read(n.id);
      Navigator.pop(context);
      final outer = widget.outer;
      switch (n.target) {
        case NoteTarget.profile:
          outer.go('/profile');
        case NoteTarget.conversation:
          outer.push(Paths.conversation(n.targetId!));
        case NoteTarget.interest:
          showReviewInterestSheet(outer);
        case NoteTarget.project:
          outer.push(Paths.project(n.targetId!));
        case NoteTarget.person:
          outer.push(Paths.person(n.targetId!));
        case NoteTarget.houseProject:
          outer.push(HousePaths.project(n.targetId!));
        case NoteTarget.post:
          outer.push(Paths.post(n.targetId!));
        case NoteTarget.houseInvite:
          showHouseInviteSheet(
            outer,
            inviteId: n.targetId!,
            houseId: n.actorId,
            houseName: n.actor,
          );
      }
    }

    Widget head(String t, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              t,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.text2,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );

    List<Widget> rows(List<AppNotification> list, {bool quiet = false}) => [
      for (final (i, n) in list.indexed) ...[
        if (i > 0) Divider(height: 1, color: AppColors.line),
        _Row(
          n,
          unread: unread.contains(n.id),
          quiet: quiet,
          forName: _who == 'all' && n.forId != null
              ? c.org(n.forId!).name
              : null,
          onTap: () => open(n),
        ),
      ],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (whos.length > 1) ...[
          SizedBox(
            height: 36,
            child: MouseDrag(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final w in [...whos, 'all']) ...[
                    PillChip(
                      label: newFor(w) > 0 && w != _who
                          ? '${label(w)} · ${newFor(w)}'
                          : label(w),
                      on: _who == w,
                      onTap: () => setState(() => _who = w),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (fresh.isNotEmpty) ...[
          head(
            'New',
            trailing: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: () {
                  for (final n in fresh) {
                    ref.read(unreadIdsProvider.notifier).read(n.id);
                  }
                },
                child: const Text(
                  'Mark all as read',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          ...rows(fresh),
          const SizedBox(height: 24),
        ],
        if (earlier.isNotEmpty) ...[
          head('Earlier'),
          ...rows(earlier),
          const SizedBox(height: 24),
        ],
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(
              children: [
                Text("You're all caught up", style: AppText.sectionTitle),
                if (network.isEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'New activity around your work and network will appear here.',
                    textAlign: TextAlign.center,
                    style: AppText.meta,
                  ),
                ],
                if (elsewhere != null) ...[
                  const SizedBox(height: 10),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: TapDetector(
                      onTap: () => setState(() => _who = elsewhere),
                      child: Text(
                        '${label(elsewhere)} has ${newFor(elsewhere)} new',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (network.isNotEmpty) ...[
          head('From your network'),
          ...rows(network, quiet: true),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(
    this.n, {
    required this.unread,
    required this.quiet,
    required this.onTap,
    this.forName,
  });

  /// "For Konark Pictures", when showing everyone's.
  final String? forName;

  final AppNotification n;
  final bool unread;
  final bool quiet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strong = unread
        ? AppColors.text
        : (quiet ? AppColors.text : AppColors.text2);
    final size = quiet ? 14.0 : 15.0;
    return Pressable(
      scale: 0.99,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: quiet ? 10 : 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PartyAvatar(n.actorId, size: quiet ? 36 : 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (forName != null)
                    Text(
                      'For $forName',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text2,
                      ),
                    ),
                  Text.rich(
                    TextSpan(
                      children: [
                        if (n.actor.isNotEmpty)
                          TextSpan(
                            text: n.actor,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: unread || quiet
                                  ? AppColors.text
                                  : AppColors.text2,
                            ),
                          ),
                        TextSpan(text: n.text),
                      ],
                    ),
                    style: TextStyle(
                      fontSize: size,
                      height: 1.4,
                      color: quiet ? AppColors.text2 : strong,
                    ),
                  ),
                  if (n.detail != null)
                    Text(
                      n.detail!,
                      style: TextStyle(fontSize: 13, color: AppColors.text2),
                    ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      text: n.time,
                      children: [
                        if (n.toReview && unread)
                          TextSpan(
                            text: ' · To review',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                      ],
                    ),
                    style: TextStyle(fontSize: 12, color: AppColors.text2),
                  ),
                ],
              ),
            ),
            if (unread)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(left: 10, top: 16),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
