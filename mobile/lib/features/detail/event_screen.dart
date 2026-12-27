import '../../data/personal.dart';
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
import '../../core/widgets/links.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/save_button.dart';
import '../../core/widgets/stars.dart';
import '../../data/catalog.dart';
import '../../data/events.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/sample_data.dart';
import '../../data/saved.dart';
import '../discover/discover_data.dart';
import '../house/identity_sheet.dart';
import '../shared/report_sheet.dart';
import '../profile/widgets/profile_widgets.dart' show FloatBtn;
import 'detail_widgets.dart';

String eventKind(EventType t) => t.kind;

/// The viewer's email, offered when requesting a place.
const _accountEmail = 'kiran@example.com';

/// An event, for attendees and for the organiser who runs it (`event`).
class EventScreen extends ConsumerWidget {
  const EventScreen(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final e = c.events.where((x) => x.id == id).firstOrNull;
    if (e == null) return const GoneScreen('This event is unavailable');
    final host = c.ownerName(e.hostId);
    final hostIsOrg = c.isOrg(e.hostId);
    final acting = ref.watch(actingProvider);
    final requests = ref.watch(eventRequestsProvider);
    final status = eventStatus(e, requests);
    final manage = canManageEvent(acting, e);
    final elsewhere = ownsEventElsewhere(
      acting,
      ref.watch(membershipsProvider),
      e,
    );
    final mine = myEventRequest(requests, e.id);
    final saved = ref.watch(savedProvider).contains(e.id);
    final following = ref.watch(followingProvider).contains(e.hostId);
    final media = MediaQuery.of(context);
    final forHost = requests.where(
      (r) => r.eventId == e.id && r.status != EventRequestStatus.withdrawn,
    );
    final pending = forHost
        .where((r) => r.status == EventRequestStatus.pending)
        .length;
    final confirmed = confirmedCount(e.id, requests);
    final project = e.projectId == null ? null : c.project(e.projectId!);
    final confirmedHere =
        manage || mine?.status == EventRequestStatus.confirmed;

    final banner = switch (status) {
      EventStatus.cancelled => 'The organiser cancelled this event.',
      EventStatus.full => 'Full',
      EventStatus.closed => 'Closed',
      EventStatus.ended => 'Ended',
      EventStatus.today => 'Today',
      EventStatus.upcoming => null,
    };

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            children: [
              SizedBox(
                height: media.padding.top + 273,
                width: double.infinity,
                child: AppPhoto(e.media),
              ),
              Container(
                margin: EdgeInsets.only(top: media.padding.top + 241),
                padding: EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  30,
                  AppSpace.gutter,
                  40 + media.padding.bottom,
                ),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(32),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (elsewhere) ...[
                      _Notice(
                        text:
                            'This event belongs to $host. Switch identity to manage it.',
                        action: 'Switch to organiser',
                        onAction: () => switchActing(
                          context,
                          ref,
                          e.hostId == Sample.viewerId ? 'self' : e.hostId,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      eventKind(e.type),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accent,
                      ),
                    ),
                    // Measured: kind, 6, title (30/1.4), 12, a 40-tall byline.
                    const SizedBox(height: 6),
                    Text(
                      e.title,
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Pressable(
                      scale: 0.98,
                      onTap: () => context.openParty(ref, e.hostId),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PartyAvatar(e.hostId, size: 24),
                            const SizedBox(width: 8),
                            Text.rich(
                              TextSpan(
                                text: 'By ',
                                children: [
                                  TextSpan(
                                    text: host,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ],
                              ),
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.text2,
                              ),
                            ),
                            if (hostIsOrg) ...[
                              const SizedBox(width: 8),
                              VerifiedBadge(size: 13, color: AppColors.text2),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (banner != null) ...[
                      const SizedBox(height: 14),
                      _Banner(banner, stop: status == EventStatus.cancelled),
                    ],
                    if (e.changed && !e.cancelled) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Event details have changed. Please check the time and location.',
                        style: AppText.meta,
                      ),
                    ],
                    const SizedBox(height: 14),
                    InfoGroup(
                      rows: [
                        InfoRow(
                          icon: LucideIcons.calendarDays,
                          primary: Fmt.dayDateTime(e.start),
                          secondary: e.end == null
                              ? null
                              : 'Ends ${Fmt.dayDateTime(e.end!)}',
                        ),
                        if (e.online)
                          const InfoRow(
                            icon: LucideIcons.mapPin,
                            primary: 'Online event',
                            secondary:
                                'Joining details are shared once your place is confirmed',
                          )
                        else
                          InfoRow(
                            icon: LucideIcons.mapPin,
                            primary: e.venue,
                            secondary: e.city,
                            action: 'View on map',
                            onAction: () => openLink(
                              context,
                              'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('${e.venue}, ${e.city}')}',
                            ),
                          ),
                        if (project != null)
                          InfoRow(
                            icon: LucideIcons.clapperboard,
                            primary: project.title,
                            secondary: project.format,
                            action: 'View project',
                            onAction: () =>
                                context.push(Paths.project(project.id)),
                          ),
                        InfoRow(
                          icon: LucideIcons.ticket,
                          primary: 'Free',
                          secondary: e.capacity == null
                              ? 'The organiser confirms each request'
                              : '${e.capacity} ${e.capacity == 1 ? 'place' : 'places'} · the organiser confirms each request',
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (manage) ...[
                      AppButton(
                        'Requests · $pending',
                        icon: LucideIcons.users,
                        size: ButtonSize.l,
                        expand: true,
                        onTap: () => _showRequests(context, e.id),
                      ),
                      const SizedBox(height: 10),
                      Text(_counts(confirmed, e.capacity), style: AppText.meta),
                    ] else
                      _Attendance(event: e, host: host),
                    // 20 under the block, 12 gap, 28 margin, 30 padding.
                    const SizedBox(height: 90),
                    const Text('About', style: AppText.sectionTitle),
                    const SizedBox(height: 12),
                    BodyText(e.summary),
                    if (e.audience.isNotEmpty) ...[
                      const SizedBox(height: 64),
                      const Text(
                        'Who this is for',
                        style: AppText.sectionTitle,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        e.audience.join(', '),
                        style: const TextStyle(fontSize: 17),
                      ),
                    ],
                    const SizedBox(height: 64),
                    const Text('Hosted by', style: AppText.sectionTitle),
                    const SizedBox(height: 8),
                    _HostRow(
                      id: e.hostId,
                      following: actingParty(acting) == e.hostId
                          ? null
                          : following,
                    ),
                    if (e.online) ...[
                      const SizedBox(height: 40),
                      const Text(
                        'Joining the event',
                        style: AppText.sectionTitle,
                      ),
                      const SizedBox(height: 12),
                      if (e.joiningUrl != null && confirmedHere && !e.cancelled)
                        AppButton(
                          'Open joining link',
                          icon: LucideIcons.externalLink,
                          variant: ButtonVariant.secondary,
                          onTap: () => openLink(context, e.joiningUrl!),
                        )
                      else
                        Text(
                          e.cancelled
                              ? 'This event was cancelled. Joining details are no longer available.'
                              : mine?.status == EventRequestStatus.confirmed
                              ? 'The organiser will share joining details with you.'
                              : 'Joining details are shared after your place is confirmed.',
                          style: AppText.meta,
                        ),
                    ],
                    if (e.link != null) ...[
                      const SizedBox(height: 24),
                      Pressable(
                        onTap: () => openLink(context, e.link!),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'More information',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(LucideIcons.externalLink, size: 14),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Pressable(
                      onTap: () => toggleSaved(context, ref, e.id),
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
                            style: TextStyle(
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
              Positioned(
                top: media.padding.top + 4,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    FloatBtn(
                      LucideIcons.chevronLeft,
                      label: 'Back',
                      onTap: () => context.pop(),
                    ),
                    const Spacer(),
                    FloatBtn(
                      LucideIcons.share,
                      label: 'Share ${e.title}',
                      onTap: () => showShareSheet(
                        context,
                        ref,
                        label: e.title,
                        path: Paths.event(e.id),
                      ),
                    ),
                    const SizedBox(width: 6),
                    FloatBtn(
                      LucideIcons.ellipsis,
                      label: 'More options for ${e.title}',
                      onTap: () => _more(context, ref, e, manage, status),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _counts(int confirmed, int? capacity) =>
      '$confirmed confirmed${capacity == null ? '' : ' · ${(capacity - confirmed).clamp(0, capacity)} places remaining'}';

  void _more(
    BuildContext context,
    WidgetRef ref,
    AppEvent e,
    bool manage,
    EventStatus status,
  ) {
    final live = !e.cancelled && status != EventStatus.ended;
    showAppSheet<void>(
      context,
      title: e.title,
      builder: (sheet) {
        void then(VoidCallback f) {
          Navigator.pop(sheet);
          f();
        }

        if (manage && !live) {
          return Text(e.cancelled ? 'Cancelled' : 'Ended', style: AppText.meta);
        }
        return Group(
          children: manage
              ? [
                  GroupRow(
                    icon: LucideIcons.pencil,
                    label: 'Edit event',
                    onTap: () => then(
                      () => context.push(Paths.composeEvent(edit: e.id)),
                    ),
                  ),
                  if (!e.closed)
                    GroupRow(
                      label: 'Close requests',
                      onTap: () => then(() => _confirm(context, e, false)),
                    ),
                  GroupRow(
                    icon: LucideIcons.ban,
                    label: 'Cancel event',
                    onTap: () => then(() => _confirm(context, e, true)),
                  ),
                ]
              : [
                  GroupRow(
                    icon: LucideIcons.flag,
                    label: 'Report event',
                    onTap: () => then(
                      () => showReportSheet(
                        context,
                        subject: e.title,
                        kind: ReportKind.event,
                        partyId: e.hostId,
                        itemType: 'event',
                        itemId: e.id,
                      ),
                    ),
                  ),
                ],
        );
      },
    );
  }

  /// "Cancel this event?" or "Close requests?".
  static void _confirm(BuildContext context, AppEvent e, bool cancel) {
    // Read through the app's container: callers may be sheets that close
    // before this one confirms.
    final store = ProviderScope.containerOf(context, listen: false);
    showAppSheet<void>(
      context,
      title: cancel ? 'Cancel this event?' : 'Close requests?',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            cancel
                ? 'Pending and confirmed attendees will receive a notification.'
                : 'Confirmed places stay confirmed. Remaining pending requests will be told that a place could not be offered.',
            style: const TextStyle(fontSize: 16, height: 1.45),
          ),
          const SizedBox(height: 18),
          AppButton(
            cancel ? 'Cancel event' : 'Close requests',
            size: ButtonSize.l,
            variant: ButtonVariant.danger,
            onTap: () {
              final current = store.read(catalogProvider).event(e.id);
              store
                  .read(eventEditsProvider.notifier)
                  .set(
                    cancel
                        ? current.copyWith(cancelled: true)
                        : current.copyWith(closed: true),
                  );
              store.read(eventRequestsProvider.notifier).closePending(e.id);
              Navigator.pop(sheet);
              showToast(
                context,
                cancel ? 'Event cancelled.' : 'Requests closed.',
              );
            },
          ),
          const SizedBox(height: 10),
          AppButton(
            'Keep it',
            size: ButtonSize.l,
            variant: ButtonVariant.secondary,
            onTap: () => Navigator.pop(sheet),
          ),
        ],
      ),
    );
  }

  static void _showRequests(BuildContext context, String eventId) =>
      showAppSheet<void>(
        context,
        title: 'Requests',
        tall: true,
        builder: (_) => _Requests(eventId: eventId, outer: context),
      );
}

/// The organiser's list: pending, confirmed, and those not offered a place.
class _Requests extends ConsumerWidget {
  const _Requests({required this.eventId, required this.outer});

  final String eventId;
  final BuildContext outer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final e = c.event(eventId);
    final all = ref
        .watch(eventRequestsProvider)
        .where(
          (r) =>
              r.eventId == eventId && r.status != EventRequestStatus.withdrawn,
        )
        .toList();
    final status = eventStatus(e, ref.watch(eventRequestsProvider));
    final pending = all.where((r) => r.status == EventRequestStatus.pending);
    final confirmed = all
        .where((r) => r.status == EventRequestStatus.confirmed)
        .length;
    final canAccept =
        status != EventStatus.full &&
        !e.closed &&
        !e.cancelled &&
        e.start.isAfter(DateTime.now());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${pending.length} pending · ${EventScreen._counts(confirmed, e.capacity)}',
          style: AppText.meta,
        ),
        if (status == EventStatus.full) ...[
          const SizedBox(height: 6),
          Text(
            'New requests are paused. Pending requests stay here in case a place becomes free.',
            style: AppText.meta,
          ),
        ],
        for (final (s, title) in [
          (EventRequestStatus.pending, 'Pending'),
          (EventRequestStatus.confirmed, 'Confirmed attendees'),
          (EventRequestStatus.notAccommodated, 'Requests closed'),
        ])
          if (all.any((r) => r.status == s)) ...[
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            for (final r in all.where((r) => r.status == s))
              _RequestCard(
                request: r,
                onAccept: s == EventRequestStatus.pending
                    ? (canAccept
                          ? () {
                              ref
                                  .read(eventRequestsProvider.notifier)
                                  .accept(r.id);
                              showToast(outer, 'Place confirmed.');
                            }
                          : null)
                    : null,
                accepting: s == EventRequestStatus.pending,
              ),
          ],
        if (all.isEmpty) ...[
          const SizedBox(height: 32),
          const Center(
            child: Text(
              'No requests yet',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'People who request a place will appear here.',
              textAlign: TextAlign.center,
              style: AppText.meta,
            ),
          ),
        ],
        if (!e.closed && !e.cancelled && status != EventStatus.ended) ...[
          const SizedBox(height: 24),
          AppButton(
            'Close requests',
            size: ButtonSize.l,
            variant: ButtonVariant.secondary,
            onTap: () {
              Navigator.pop(context);
              EventScreen._confirm(outer, e, false);
            },
          ),
        ],
      ],
    );
  }
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard({
    required this.request,
    required this.onAccept,
    required this.accepting,
  });

  final EventRequest request;
  final VoidCallback? onAccept;

  /// Pending requests show Accept (disabled when no place can be given).
  final bool accepting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(catalogProvider).person(request.personId);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppDecor.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Pressable(
            scale: 0.98,
            onTap: () {
              Navigator.pop(context);
              context.push(Paths.person(p.id));
            },
            child: Row(
              children: [
                PartyAvatar(p.id, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        [p.role, p.city].where((s) => s.isNotEmpty).join(' · '),
                        style: AppText.meta,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (request.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              request.note,
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
          ],
          const SizedBox(height: 8),
          Pressable(
            onTap: () => openLink(context, 'mailto:${request.email}'),
            child: Text(
              request.email,
              style: AppText.meta.copyWith(
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          if (accepting) ...[
            const SizedBox(height: 12),
            AppButton('Accept', size: ButtonSize.s, onTap: onAccept),
          ],
        ],
      ),
    );
  }
}

/// What an attendee sees: the request button or where their request stands.
class _Attendance extends ConsumerWidget {
  const _Attendance({required this.event, required this.host});

  final AppEvent event;
  final String host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = event;
    final requests = ref.watch(eventRequestsProvider);
    final mine = myEventRequest(requests, e.id);
    final status = eventStatus(e, requests);
    final pending = mine?.status == EventRequestStatus.pending;
    final confirmed = mine?.status == EventRequestStatus.confirmed;
    final closed = e.closed || !e.start.isAfter(DateTime.now());
    final canRequest =
        (status == EventStatus.upcoming || status == EventStatus.today) &&
        !pending &&
        !confirmed &&
        mine?.status != EventRequestStatus.notAccommodated;

    final Widget state;
    if (e.cancelled) {
      state = const _Status('Event cancelled');
    } else if (confirmed) {
      state = const _Status(
        'Place confirmed',
        'You have a place at this event.',
      );
    } else if (pending && !closed) {
      state = const _Status(
        'Request sent',
        'The organiser will review your request and contact you if you get a place.',
      );
    } else if (mine?.status == EventRequestStatus.notAccommodated ||
        (pending && closed)) {
      state = const _Status(
        'Requests closed',
        'We couldn’t offer you a place at this event.',
      );
    } else if (canRequest) {
      state = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            'Request to attend',
            size: ButtonSize.l,
            expand: true,
            onTap: () => showAppSheet<void>(
              context,
              title: 'Request to attend',
              builder: (_) => _RequestForm(event: e, host: host),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'The organiser reviews requests before confirming places.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.35,
              color: AppColors.text2,
            ),
          ),
        ],
      );
    } else {
      state = _Status(
        status == EventStatus.full
            ? 'This event is full. New requests are paused.'
            : 'Requests are closed.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        state,
        if (mine?.status == EventRequestStatus.withdrawn) ...[
          const SizedBox(height: 8),
          Text('You withdrew your request.', style: AppText.meta),
        ],
        if (!e.cancelled &&
            e.start.isAfter(DateTime.now()) &&
            (pending || confirmed))
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              confirmed ? 'Give up your place' : 'Withdraw request',
              variant: ButtonVariant.plain,
              onTap: () => _withdraw(context, ref, e, confirmed),
            ),
          ),
      ],
    );
  }

  void _withdraw(
    BuildContext context,
    WidgetRef ref,
    AppEvent e,
    bool confirmed,
  ) {
    showAppSheet<void>(
      context,
      title: confirmed ? 'Give up your place?' : 'Withdraw request?',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            confirmed
                ? 'Your place will become available to someone else.'
                : 'The organiser will no longer consider your request.',
            style: const TextStyle(fontSize: 16, height: 1.45),
          ),
          const SizedBox(height: 18),
          AppButton(
            confirmed ? 'Give up place' : 'Withdraw request',
            size: ButtonSize.l,
            variant: ButtonVariant.danger,
            onTap: () {
              ref.read(eventRequestsProvider.notifier).withdraw(e.id);
              Navigator.pop(sheet);
              showToast(
                context,
                confirmed ? 'Place released.' : 'Request withdrawn.',
              );
            },
          ),
          const SizedBox(height: 10),
          AppButton(
            'Keep it',
            size: ButtonSize.l,
            variant: ButtonVariant.secondary,
            onTap: () => Navigator.pop(sheet),
          ),
        ],
      ),
    );
  }
}

/// Email and an optional note, then "Request sent" (`eB` form).
class _RequestForm extends ConsumerStatefulWidget {
  const _RequestForm({required this.event, required this.host});

  final AppEvent event;
  final String host;

  @override
  ConsumerState<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends ConsumerState<_RequestForm> {
  late final _email = TextEditingController(
    text:
        myEventRequest(
          ref.read(eventRequestsProvider),
          widget.event.id,
        )?.email ??
        ref.read(personalProvider)?.email ??
        _accountEmail,
  );
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _note.dispose();
    super.dispose();
  }

  void _send() {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    ref
        .read(eventRequestsProvider.notifier)
        .request(widget.event.id, email, _note.text.trim());
    // The prototype retitles the sheet; here a "Request sent" sheet follows.
    final outer = Navigator.of(context, rootNavigator: true).context;
    Navigator.pop(context);
    showAppSheet<void>(
      outer,
      title: 'Request sent',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'The organiser will review your request and contact you if you get a place.',
            style: TextStyle(fontSize: 16, height: 1.45),
          ),
          const SizedBox(height: 18),
          AppButton(
            'Done',
            size: ButtonSize.l,
            onTap: () => Navigator.pop(sheet),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(catalogProvider).viewer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Requesting as ${me.name}', style: AppText.meta),
        const SizedBox(height: 16),
        const FieldLabel('Email'),
        AppField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          maxLength: 254,
        ),
        const SizedBox(height: 6),
        Text(
          'Your email is shared only with ${widget.host} for this event. It does not appear on your public profile.',
          style: AppText.meta,
        ),
        const SizedBox(height: 16),
        const FieldLabel('Note to organiser', optional: true),
        AppField(controller: _note, maxLines: 3, minLines: 2, maxLength: 300),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(fontSize: 14, color: AppColors.danger),
          ),
        ],
        const SizedBox(height: 14),
        AppButton('Send request', size: ButtonSize.l, onTap: _send),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.title, [this.body]);

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          if (body != null) ...[
            const SizedBox(height: 2),
            Text(body!, style: const TextStyle(fontSize: 14, height: 1.4)),
          ],
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, {this.stop = false});

  final String text;
  final bool stop;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: stop
            ? Color.alphaBlend(
                AppColors.danger.withValues(alpha: 0.12),
                AppColors.surface,
              )
            : AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: stop ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.text,
    required this.action,
    required this.onAction,
  });

  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: AppText.meta),
          const SizedBox(height: 10),
          AppButton(
            action,
            size: ButtonSize.s,
            variant: ButtonVariant.secondary,
            onTap: onAction,
          ),
        ],
      ),
    );
  }
}

/// Host with a follow toggle (`.ev-host-card`).
class _HostRow extends ConsumerWidget {
  const _HostRow({required this.id, required this.following});

  final String id;

  /// Null hides the follow button.
  final bool? following;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final isOrg = c.isOrg(id);
    return Pressable(
      scale: 0.98,
      onTap: () => context.openParty(ref, id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            if (isOrg)
              OrgMark(c.org(id).initials, logo: c.org(id).logo, size: 44)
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
                  Text(
                    isOrg ? 'Production house' : 'Event organiser',
                    style: AppText.meta,
                  ),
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
