import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/save_button.dart';
import '../../core/widgets/stars.dart';
import '../../data/activity.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/saved.dart';
import '../../data/sample_data.dart';
import '../../core/format.dart';
import '../house/identity_sheet.dart';
import '../house/role_sheets.dart';
import '../inbox/inbox_data.dart';
import '../inbox/inbox_sheets.dart';
import '../shared/report_sheet.dart';
import '../profile/widgets/profile_widgets.dart' show FloatBtn;
import 'detail_widgets.dart';
import '../../core/widgets/key_tap.dart';

String kindLabel(OpportunityKind k) => switch (k) {
  OpportunityKind.crew => 'Crew job',
  OpportunityKind.collab => 'Collaboration',
  OpportunityKind.casting => 'Casting',
};

class OpportunityScreen extends ConsumerWidget {
  const OpportunityScreen(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final o = c.opportunities.where((x) => x.id == id).firstOrNull;
    if (o == null) {
      return const GoneScreen(
        'This role has closed',
        body: 'Anything you sent is still in your activity.',
      );
    }
    final ownerId = o.orgId ?? o.authorId!;
    final owner = c.ownerName(ownerId);
    final isOrg = o.orgId != null;
    final acting = ref.watch(actingProvider);
    final houseRole =
        o.orgId != null &&
        ref.watch(membershipsProvider).any((m) => m.orgId == o.orgId);
    final mine = o.authorId == Sample.viewerId || houseRole;
    final sent = ref.watch(interestsSentProvider).containsKey(o.id);
    final saved = ref.watch(savedProvider).contains(o.id);
    final media = MediaQuery.of(context);
    final interestCount = [
      ...ref.watch(interestsReceivedProvider),
      ...ref.watch(houseInterestsProvider),
    ].where((i) => i.opportunityId == o.id).length;
    final closedReason = ref.watch(closedRolesProvider)[o.id];

    final withdrawn = ref.watch(withdrawnInterestProvider).contains(o.id);
    final blocked = ref.watch(blockedProvider).contains(ownerId);
    final chat = ref
        .watch(conversationsProvider)
        .where((t) => t.context.refId == o.id)
        .firstOrNull;
    final filled = closedReason?.startsWith('Filled') ?? false;
    final edit = ref.watch(roleEditsProvider)[o.id];
    final edited = [
      if (edit?.city != null) 'Location',
      if (edit?.dates != null) 'Dates',
      if (edit?.about != null) 'About',
    ];
    final days = o.closesInDays;
    // Past its closing date: no longer taking interest.
    final expired = closedReason == null && days != null && days < 0;
    final soon = days != null && days >= 0 && days <= 5;
    String closesOn() =>
        Fmt.date(DateTime.now().add(Duration(days: days ?? 0)));

    // What the bar says on the left, then its action (`yz` booking bar).
    var title = o.paid ? o.compensation : 'Unpaid';
    var subtitle = switch (days) {
      null => o.dates,
      < 0 => 'Closed ${closesOn()}',
      0 => 'Closes today',
      1 => 'Closes tomorrow',
      _ when soon => 'Closes in $days days',
      _ => 'Closes ${closesOn()}',
    };
    var urgent = soon;
    Widget? action;
    if (closedReason != null) {
      title = filled ? 'Role filled' : 'Role closed';
      subtitle = closedReason;
      urgent = false;
      if (mine && !filled) {
        action = AppButton(
          'Reopen',
          variant: ButtonVariant.secondary,
          onTap: () => ref.read(closedRolesProvider.notifier).reopen(o.id),
        );
      } else if (mine) {
        action = AppButton(
          'Open a new role',
          variant: ButtonVariant.secondary,
          onTap: () {
            final id = openRoleAgain(ref, o);
            context.push(Paths.opportunity(id));
            showToast(
              context,
              'New role opened. The filled one stays on record.',
            );
          },
        );
      }
    } else if (expired && !mine) {
      title = 'Applications closed';
      subtitle = 'This role closed on ${closesOn()}';
      urgent = false;
    } else if (mine) {
      action = AppButton(
        interestCount > 0 ? 'Review $interestCount' : 'Review interest',
        onTap: () => showReviewInterestSheet(
          context,
          asId: houseRole ? o.orgId : null,
          opportunityId: o.id,
        ),
      );
    } else if (blocked) {
      title = 'You blocked $owner';
      subtitle = 'Unblock from their page to respond';
      urgent = false;
    } else if (acting != 'self') {
      // Interest and messages about roles are personal.
      title = 'Responses are personal';
      subtitle = "You're acting as the house";
      urgent = false;
      action = AppButton(
        'Switch to you',
        variant: ButtonVariant.secondary,
        onTap: () => switchActing(context, ref, 'self'),
      );
    } else if (sent && chat != null) {
      title = 'In conversation';
      subtitle = 'Changed your mind? Say so in the chat';
      urgent = false;
      action = AppButton(
        'Open chat',
        onTap: () => context.push(Paths.conversation(chat.id)),
      );
    } else if (sent) {
      title = 'Interest sent ✓';
      subtitle = "$owner will message you if it's a fit";
      urgent = false;
      action = AppButton(
        'Withdraw',
        variant: ButtonVariant.secondary,
        onTap: () => ref.read(interestsSentProvider.notifier).withdraw(o.id),
      );
    } else if (o.messageable) {
      action = SignatureButton(
        'Message',
        onTap: () {
          final cid = ref
              .read(conversationsProvider.notifier)
              .start(
                ownerId,
                ThreadContext(
                  ThreadKind.collab,
                  'Collaboration',
                  '${o.role} · ${o.project}',
                  refId: o.id,
                ),
                media: o.media,
              );
          context.push(Paths.conversation(cid));
        },
      );
    } else {
      if (withdrawn) {
        title = 'No longer interested';
        subtitle = 'Withdrawn. You can show interest again.';
        urgent = false;
      }
      action = SignatureButton(
        'Show interest',
        onTap: () => showInterestSheet(context, o),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          ScrollSolid(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Stack(
                    children: [
                      SizedBox(
                        height: 500,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: Color(0xFF111111)),
                            AppPhoto(o.media),
                            Positioned(
                              left: 20,
                              bottom: 60,
                              child: PlateLabel(kindLabel(o.kind)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.only(top: 460),
                        padding: EdgeInsets.fromLTRB(
                          AppSpace.gutter,
                          24,
                          AppSpace.gutter,
                          120 + media.padding.bottom,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.bg,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              o.projectType,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.text2,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              o.role,
                              style: const TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.w600,
                                height: 1.04,
                                letterSpacing: -0.36,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Pressable(
                              scale: 0.98,
                              onTap: () => context.openParty(ref, ownerId),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      PartyAvatar(ownerId, size: 26),
                                      const SizedBox(width: 8),
                                      Text(
                                        owner,
                                        style: const TextStyle(fontSize: 17),
                                      ),
                                      if (isOrg) ...[
                                        const SizedBox(width: 4),
                                        const VerifiedBadge(),
                                      ],
                                    ],
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 34),
                                    child: Text(
                                      o.project,
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: AppColors.text2,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (mine && closedReason == null) ...[
                              // `.link` then `.link--muted`, 18 apart.
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: TapDetector(
                                      onTap: () => showEditRoleSheet(
                                        context,
                                        ref,
                                        role: o,
                                      ),
                                      child: Text(
                                        'Edit role',
                                        style: TextStyle(
                                          fontSize: 15,
                                          height: 1.6,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.text,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 18),
                                  MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: TapDetector(
                                      onTap: () => showCloseRoleSheet(
                                        context,
                                        ref,
                                        role: o,
                                      ),
                                      child: Text(
                                        'Close role',
                                        style: TextStyle(
                                          fontSize: 17,
                                          height: 1.4,
                                          color: AppColors.text,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (!mine && sent && edited.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              _Note(
                                'Updated since you showed interest: ${edited.join(', ')}',
                              ),
                            ],
                            if (!mine && closedReason != null) ...[
                              const SizedBox(height: 10),
                              const _Note(
                                'This role is no longer open. Anything you sent stays in your activity.',
                              ),
                            ],
                            const SizedBox(height: 14),
                            InfoGroup(
                              rows: [
                                InfoRow(
                                  icon: LucideIcons.mapPin,
                                  primary: o.city,
                                ),
                                InfoRow(
                                  icon: LucideIcons.calendarDays,
                                  primary: o.dates,
                                ),
                                if (o.language != null &&
                                    !o.projectType.toLowerCase().contains(
                                      o.language!.toLowerCase(),
                                    ))
                                  InfoRow(
                                    icon: LucideIcons.languages,
                                    primary: o.language!,
                                  ),
                              ],
                            ),
                            if (o.kind != OpportunityKind.collab && !mine) ...[
                              const SizedBox(height: 14),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.only(top: 3),
                                    child: Icon(
                                      LucideIcons.users,
                                      size: 14,
                                      color: AppColors.text2,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '$owner sees your profile and decides whether to message you',
                                      style: TextStyle(
                                        fontSize: 15,
                                        height: 1.4,
                                        color: AppColors.text2,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (!mine && acting != 'self') ...[
                              const SizedBox(height: 16),
                              const ActingNotice(what: 'Interest is personal.'),
                            ],
                            Padding(
                              padding: EdgeInsets.symmetric(vertical: 28),
                              child: Divider(height: 1, color: AppColors.line),
                            ),
                            const DetailSectionTitle('About'),
                            BodyText(o.about),
                            if (o.lookingFor.isNotEmpty) Bullets(o.lookingFor),
                            if (o.highlight != null) ...[
                              const SizedBox(height: 16),
                              Text(
                                o.highlight!,
                                style: AppText.meta.copyWith(fontSize: 15),
                              ),
                            ],
                            // The role's questions, for the house and for
                            // roles that take messages.
                            if (o.questions.isNotEmpty &&
                                (mine || o.allowDM == true)) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 28,
                                ),
                                child: Divider(
                                  height: 1,
                                  color: AppColors.line,
                                ),
                              ),
                              const DetailSectionTitle('Questions'),
                              for (final (i, q) in o.questions.indexed)
                                Padding(
                                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 20,
                                        child: Text(
                                          '${i + 1}.',
                                          style: const TextStyle(
                                            fontSize: 17,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          q,
                                          style: const TextStyle(
                                            fontSize: 17,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                            TrustNote(
                              onReport: () => showReportSheet(
                                context,
                                subject: '${o.role} · ${o.project}',
                                partyId: ownerId,
                                itemType: 'role',
                                itemId: o.id,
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
                  label: 'Share',
                  onTap: () => showShareSheet(
                    context,
                    ref,
                    label: '${o.role} · ${o.project}',
                    path: Paths.opportunity(o.id),
                  ),
                ),
                FloatBtn(
                  saved ? Icons.bookmark : LucideIcons.bookmark,
                  label: saved ? 'Saved' : 'Save',
                  onTap: () {
                    toggleSaved(context, ref, o.id);
                  },
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: BookingBar(
              title: title,
              subtitle: subtitle,
              urgent: urgent,
              action: action ?? const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Optional answers and a note, then send (`showInterest`).
Future<void> showInterestSheet(BuildContext context, Opportunity o) =>
    showAppSheet<void>(
      context,
      title: 'Show interest',
      builder: (_) => _InterestBody(o: o, outer: context),
    );

class _InterestBody extends ConsumerStatefulWidget {
  const _InterestBody({required this.o, required this.outer});

  final Opportunity o;
  final BuildContext outer;

  @override
  ConsumerState<_InterestBody> createState() => _InterestBodyState();
}

class _InterestBodyState extends ConsumerState<_InterestBody> {
  final _note = TextEditingController();
  bool _how = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    final owner = ref.watch(catalogProvider).ownerName(o.orgId ?? o.authorId!);
    final steps = [
      ('$owner sees your profile', ', your verified credits and your work.'),
      (
        "If it's a fit, they message you.",
        " You can't message them from here.",
      ),
      ('You can withdraw', ' any time before they message you.'),
    ];
    // After the first time, the steps fold under "How interest works".
    final seen =
        ref.watch(interestsSentProvider).keys.any((k) => k != o.id) ||
        ref.watch(withdrawnInterestProvider).isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (seen)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(AppRadii.m),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$owner sees your profile',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const TextSpan(
                        text: ' and decides whether to message you.',
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 15, height: 1.35),
                ),
                const SizedBox(height: 8),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: TapDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _how = !_how),
                    child: Row(
                      children: [
                        const Text(
                          'How interest works',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Icon(
                          _how
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (!seen || _how) ...[
          if (seen) const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(AppRadii.m),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, (lead, rest)) in steps.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 22,
                          child: Text(
                            '${i + 1}.',
                            style: const TextStyle(fontSize: 15, height: 1.35),
                          ),
                        ),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: lead,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(text: rest),
                              ],
                            ),
                            style: const TextStyle(fontSize: 15, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          o.questions.isEmpty
              ? 'Optional.'
              : 'Everything below is optional. Paste a link if you have one.',
          style: TextStyle(fontSize: 16, height: 1.4, color: AppColors.text2),
        ),
        const SizedBox(height: 16),
        for (final q in o.questions) ...[
          FieldLabel(q),
          const AppField(maxLines: 2, minLines: 1),
          const SizedBox(height: 14),
        ],
        const FieldLabel('Note'),
        AppField(
          controller: _note,
          hint: "A line about why you're a fit",
          maxLines: 4,
          minLines: 2,
          maxLength: 160,
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: SignatureButton(
            'Send interest',
            height: 52,
            onTap: () {
              ref.read(interestsSentProvider.notifier).send(o.id, _note.text);
              Navigator.pop(context);
              showToast(widget.outer, 'Interest sent to $owner');
            },
          ),
        ),
      ],
    );
  }
}

/// A quiet note in the role's header (`.inline-note`).
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: Text(text, style: const TextStyle(fontSize: 14, height: 1.4)),
    );
  }
}
