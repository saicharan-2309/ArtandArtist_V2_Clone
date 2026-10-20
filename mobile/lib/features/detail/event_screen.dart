import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/stars.dart';
import '../../data/activity.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/saved.dart';
import '../discover/discover_data.dart';
import '../shared/report_sheet.dart';
import 'detail_widgets.dart';

String eventKind(EventType t) => switch (t) {
  EventType.meetup => 'Meetup or networking',
  EventType.workshop => 'Workshop or masterclass',
  EventType.screening => 'Screening or premiere',
  EventType.festival => 'Festival or market',
};

/// Who an event is for, from the prototype's `audience` field.
const _audience = <String, String>{
  'ev-konark-crew': 'Cinematography, Camera crew, Lighting',
  'ev-tara-screen-acting': 'Actors',
  'ev-kochi-market': 'Direction, Writing, Production',
  'ev-writers-read': 'Writing, Direction, Actors',
  'ev-konark-lens': 'Cinematography, Camera crew',
  'ev-sound-walk': 'Sound, Music',
};

class EventScreen extends ConsumerWidget {
  const EventScreen(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final e = c.event(id);
    final host = c.ownerName(e.hostId);
    final hostIsOrg = c.isOrg(e.hostId);
    final requested = ref.watch(eventRequestsProvider).contains(e.id);
    final saved = ref.watch(savedProvider).contains(e.id);
    final following = ref.watch(followingProvider).contains(e.hostId);
    final media = MediaQuery.of(context);
    final places = e.capacity == null
        ? 'Places by request · the organiser confirms each request'
        : '${e.capacity} places · the organiser confirms each request';

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          ListView(
            padding: EdgeInsets.zero,
            children: [
              Stack(
                children: [
                  SizedBox(
                    height: media.padding.top + 293,
                    width: double.infinity,
                    child: AppPhoto(e.media),
                  ),
                  Container(
                    margin: EdgeInsets.only(top: media.padding.top + 261),
                    padding: EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      30,
                      AppSpace.gutter,
                      40 + media.padding.bottom,
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(32),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.cancelled ? 'Cancelled' : eventKind(e.type),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: e.cancelled
                                ? AppColors.danger
                                : AppColors.accent,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          e.title,
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Pressable(
                          scale: 0.98,
                          onTap: () => context.openParty(ref, e.hostId),
                          child: Row(
                            children: [
                              PartyAvatar(e.hostId, size: 24),
                              const SizedBox(width: 8),
                              Text.rich(
                                TextSpan(
                                  text: 'By ',
                                  children: [
                                    TextSpan(
                                      text: host,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.text,
                                      ),
                                    ),
                                  ],
                                ),
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppColors.text2,
                                ),
                              ),
                              if (hostIsOrg) ...[
                                const SizedBox(width: 4),
                                const VerifiedBadge(
                                  size: 13,
                                  color: AppColors.text2,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        InfoGroup(
                          rows: [
                            InfoRow(
                              icon: LucideIcons.calendar,
                              primary: e.end == null
                                  ? Fmt.dayDateTime(e.start)
                                  : '${Fmt.dayDateTime(e.start)} – ${Fmt.time(e.end!)}',
                            ),
                            InfoRow(
                              icon: LucideIcons.mapPin,
                              primary: e.venue,
                              secondary: e.city,
                              action: 'View on map',
                              onAction: () => showToast(
                                context,
                                'Maps open once location services are connected',
                              ),
                            ),
                            InfoRow(
                              icon: LucideIcons.ticket,
                              primary: 'Free',
                              secondary: places,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        if (e.cancelled)
                          const Text(
                            'This event was cancelled by the organiser.',
                            style: TextStyle(
                              fontSize: 15,
                              color: AppColors.text2,
                            ),
                          )
                        else if (requested) ...[
                          AppButton(
                            'Requested',
                            icon: LucideIcons.check,
                            size: ButtonSize.l,
                            expand: true,
                            variant: ButtonVariant.outline,
                            onTap: () => _withdraw(context, ref, e, host),
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: Text(
                              "We'll let you know when $host confirms your place.",
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                color: AppColors.text2,
                              ),
                            ),
                          ),
                        ] else ...[
                          AppButton(
                            'Request to attend',
                            size: ButtonSize.l,
                            expand: true,
                            onTap: () => _request(context, ref, e, host),
                          ),
                          const SizedBox(height: 10),
                          const Center(
                            child: Text(
                              'The organiser reviews requests before confirming places.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                color: AppColors.text2,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 40),
                        const Text('About', style: AppText.sectionTitle),
                        const SizedBox(height: 12),
                        BodyText(e.summary),
                        if (_audience[e.id] != null) ...[
                          const SizedBox(height: 36),
                          const Text(
                            'Who this is for',
                            style: AppText.sectionTitle,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _audience[e.id]!,
                            style: const TextStyle(fontSize: 17),
                          ),
                        ],
                        if (e.speakerIds.isNotEmpty) ...[
                          const SizedBox(height: 36),
                          const Text('Speaking', style: AppText.sectionTitle),
                          const SizedBox(height: 8),
                          for (final s in e.speakerIds)
                            _HostRow(id: s, following: null),
                        ],
                        if (e.projectId != null) ...[
                          const SizedBox(height: 36),
                          const Text(
                            'The project',
                            style: AppText.sectionTitle,
                          ),
                          const SizedBox(height: 8),
                          Pressable(
                            scale: 0.98,
                            onTap: () =>
                                context.push(Paths.project(e.projectId!)),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.m,
                                  ),
                                  child: SizedBox.square(
                                    dimension: 64,
                                    child: AppPhoto(
                                      c.project(e.projectId!).media,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    c.project(e.projectId!).title,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const Icon(LucideIcons.chevronRight, size: 18),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 36),
                        const Text('Hosted by', style: AppText.sectionTitle),
                        const SizedBox(height: 8),
                        _HostRow(id: e.hostId, following: following),
                        const SizedBox(height: 24),
                        Pressable(
                          onTap: () {
                            ref.read(savedProvider.notifier).toggle(e.id);
                            showToast(
                              context,
                              saved ? 'Removed from saved' : 'Saved for later',
                            );
                          },
                          child: Row(
                            children: [
                              const SizedBox(width: 8),
                              Icon(
                                saved ? Icons.bookmark : LucideIcons.bookmark,
                                size: 20,
                              ),
                              const SizedBox(width: 14),
                              Text(
                                saved ? 'Saved' : 'Save for later',
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: AppColors.text2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            top: media.padding.top + 8,
            left: 16,
            right: 16,
            child: Row(
              children: [
                WhiteCircleBtn(
                  LucideIcons.chevronLeft,
                  label: 'Back',
                  onTap: () => context.pop(),
                ),
                const Spacer(),
                WhiteCircleBtn(
                  LucideIcons.share,
                  label: 'Share',
                  onTap: () => showShareSheet(
                    context,
                    ref,
                    label: e.title,
                    path: Paths.event(e.id),
                  ),
                ),
                const SizedBox(width: 6),
                WhiteCircleBtn(
                  LucideIcons.ellipsis,
                  label: 'More options',
                  onTap: () => showAppSheet<void>(
                    context,
                    title: '',
                    builder: (sheet) => Group(
                      children: [
                        GroupRow(
                          icon: LucideIcons.flag,
                          label: 'Report event',
                          onTap: () {
                            Navigator.pop(sheet);
                            showReportSheet(context, subject: e.title);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _request(BuildContext context, WidgetRef ref, AppEvent e, String host) {
    final note = TextEditingController();
    showAppSheet<void>(
      context,
      title: 'Request to attend',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$host sees your name, your profile and your note. Your email stays private to the organiser.',
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              color: AppColors.text2,
            ),
          ),
          const SizedBox(height: 16),
          const FieldLabel('Note', optional: true),
          AppField(controller: note, maxLines: 3, minLines: 2, maxLength: 200),
          const SizedBox(height: 12),
          AppButton(
            'Send request',
            size: ButtonSize.l,
            onTap: () {
              ref.read(eventRequestsProvider.notifier).request(e.id);
              Navigator.pop(sheet);
              showToast(context, 'Request sent to $host');
            },
          ),
        ],
      ),
    );
  }

  void _withdraw(BuildContext context, WidgetRef ref, AppEvent e, String host) {
    showAppSheet<void>(
      context,
      title: 'Your request',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "$host hasn't confirmed places yet.",
            style: const TextStyle(fontSize: 15, color: AppColors.text2),
          ),
          const SizedBox(height: 16),
          AppButton(
            'Withdraw request',
            size: ButtonSize.l,
            variant: ButtonVariant.danger,
            onTap: () {
              ref.read(eventRequestsProvider.notifier).withdraw(e.id);
              Navigator.pop(sheet);
              showToast(context, 'Request withdrawn');
            },
          ),
        ],
      ),
    );
  }
}

/// Host or speaker with a follow toggle (`.ev-host-card`).
class _HostRow extends ConsumerWidget {
  const _HostRow({required this.id, required this.following});

  final String id;

  /// Null hides the follow button.
  final bool? following;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final isOrg = c.isOrg(id);
    final sub = isOrg ? 'Production house' : c.person(id).role;
    return Pressable(
      scale: 0.98,
      onTap: () => context.openParty(ref, id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            if (isOrg)
              OrgMark(c.org(id).initials, size: 44)
            else
              PartyAvatar(id, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          c.ownerName(id),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isOrg) ...[
                        const SizedBox(width: 4),
                        const VerifiedBadge(size: 13),
                      ],
                    ],
                  ),
                  Text(sub, style: AppText.meta),
                ],
              ),
            ),
            if (following != null)
              AppButton(
                following! ? 'Following' : 'Follow',
                size: ButtonSize.s,
                variant: ButtonVariant.secondary,
                onTap: () => ref.read(followingProvider.notifier).toggle(id),
              ),
          ],
        ),
      ),
    );
  }
}
