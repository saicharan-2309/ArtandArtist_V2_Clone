import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../inbox/inbox_sheets.dart';
import 'notifications_data.dart';

/// New, earlier and network activity in one tall sheet (`notifications`).
Future<void> showNotificationsSheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'Notifications',
  tall: true,
  builder: (_) => _Body(outer: context),
);

class _Body extends ConsumerWidget {
  const _Body({required this.outer});

  final BuildContext outer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadIdsProvider);
    final mine = all.where((n) => !n.network).toList();
    final fresh = mine.where((n) => unread.contains(n.id)).toList();
    final earlier = mine.where((n) => !unread.contains(n.id)).toList();
    final network = all.where((n) => n.network).toList();

    void open(AppNotification n) {
      ref.read(unreadIdsProvider.notifier).read(n.id);
      Navigator.pop(context);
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
      }
    }

    Widget head(String t, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              t,
              style: const TextStyle(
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
        if (i > 0) const Divider(height: 1, color: AppColors.line),
        _Row(
          n,
          unread: unread.contains(n.id),
          quiet: quiet,
          onTap: () => open(n),
        ),
      ],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fresh.isNotEmpty) ...[
          head(
            'New',
            trailing: GestureDetector(
              onTap: () => ref.read(unreadIdsProvider.notifier).readAll(),
              child: const Text(
                'Mark all as read',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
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
        head('From your network'),
        ...rows(network, quiet: true),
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
  });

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
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.text2,
                      ),
                    ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      text: n.time,
                      children: [
                        if (n.toReview && unread)
                          const TextSpan(
                            text: ' · To review',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                      ],
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.text2,
                    ),
                  ),
                ],
              ),
            ),
            if (unread)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(left: 10, top: 16),
                decoration: const BoxDecoration(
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
