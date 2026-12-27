import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/stars.dart';
import '../../data/presence.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../shell/glass_tab_bar.dart';
import '../../data/house.dart';
import 'conversation_options.dart';
import 'inbox_data.dart';
import 'inbox_sheets.dart';
import 'inbox_split.dart';
import '../../shell/desktop.dart';
import '../../core/widgets/key_tap.dart';

class InboxScreen extends ConsumerWidget {
  const InboxScreen({this.pane = false, super.key});

  /// Shown as the list beside an open chat ([InboxSplit], desktop).
  final bool pane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!pane && Desktop.of(context)) return const InboxSplit();
    final filter = ref.watch(inboxFilterProvider);
    final houses = ref.watch(membershipsProvider);
    final who = houses.isEmpty ? 'self' : ref.watch(inboxWhoProvider);
    bool mine(Conversation c) => who == 'all' || (c.asId ?? 'self') == who;
    final threads = ref
        .watch(conversationsProvider)
        .where(
          (c) =>
              (!c.deleted || c.messages.isNotEmpty) &&
              filter.includes(c) &&
              mine(c),
        )
        .toList();
    final c = ref.watch(catalogProvider);
    // One interest row per identity, so Review opens the right list.
    final groups = <(String?, List<Interest>)>[
      if (who == 'self' || who == 'all')
        (null, ref.watch(interestsReceivedProvider)),
      for (final m in houses)
        if (who == 'all' || who == m.orgId)
          (
            m.orgId,
            [
              for (final i in ref.watch(houseInterestsProvider))
                if (c.opportunity(i.opportunityId).orgId == m.orgId) i,
            ],
          ),
    ];
    final bottom = MediaQuery.paddingOf(context).bottom;

    final rows = [
      if (filter != InboxFilter.productions)
        for (final (asId, list) in groups)
          if (list.isNotEmpty) _InterestRow(list, asId: asId),
      for (final c in threads) _ThreadRow(c),
    ];

    return ColoredBox(
      color: AppColors.bg,
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: _TitleBlock()),
            if (houses.isNotEmpty)
              SliverToBoxAdapter(
                child: _WhoSwitch(houses: houses, who: who),
              ),
            const SliverToBoxAdapter(child: _Chips()),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                GlassTabBar.clearance + bottom,
              ),
              sliver: rows.isEmpty
                  ? const SliverToBoxAdapter(child: _Empty())
                  : SliverList.separated(
                      itemCount: rows.length,
                      itemBuilder: (_, i) => rows[i],
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: AppColors.line),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Inbox" with the new-message button (`.title-block--top`).
class _TitleBlock extends StatelessWidget {
  const _TitleBlock();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        20,
        AppSpace.gutter,
        16,
      ),
      // Same height as the Discover title: the 48 dp button overlaps the
      // spacing above and below instead of making the row taller.
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerRight,
        children: [
          const SizedBox(
            width: double.infinity,
            child: Text(
              'Inbox',
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w600,
                height: 1.05,
                letterSpacing: -0.34,
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            child: SizedBox(
              width: 48,
              child: OverflowBox(
                maxHeight: 48,
                child: Pressable(
                  semanticLabel: 'New message',
                  scale: 0.9,
                  onTap: () => showNewMessageSheet(context),
                  child: SizedBox.square(
                    dimension: 48,
                    child: Icon(
                      LucideIcons.squarePen,
                      size: 22,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chips extends ConsumerWidget {
  const _Chips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(inboxFilterProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: 36,
        child: MouseDrag(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            itemCount: InboxFilter.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final f = InboxFilter.values[i];
              return _PillChip(
                label: f.label,
                on: f == current,
                onTap: () => ref.read(inboxFilterProvider.notifier).set(f),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Plain pill chip (`.chip`): solid ink when on, outlined when off.
class _PillChip extends StatelessWidget {
  const _PillChip({required this.label, required this.on, required this.onTap});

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
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? AppColors.text : AppColors.bg,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(
                color: on ? AppColors.text : AppColors.fillStrong,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: on ? AppColors.onText : AppColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "3 people interested" in one of the viewer's roles.
class _InterestRow extends ConsumerWidget {
  const _InterestRow(this.interests, {this.asId});

  final List<Interest> interests;

  /// The house whose interest this is; null for the viewer's own roles.
  final String? asId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final role = catalog.opportunity(interests.first.opportunityId);
    final lead = catalog.person(interests.first.personId);
    final n = interests.length;

    return Pressable(
      scale: 0.99,
      onTap: () => showReviewInterestSheet(context, asId: asId),
      child: _RowLayout(
        thumb: _Thumb(
          media: role.media,
          badge: Avatar(lead.photo, size: 28, initials: lead.initials),
        ),
        children: [
          Text(
            '$n ${n == 1 ? 'person' : 'people'} interested',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _title,
          ),
          Text(
            '${role.role} · ${role.project}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              height: 1.35,
              color: AppColors.text2,
            ),
          ),
          _ActionButton(
            label: 'Review',
            semanticLabel: 'Review interest in ${role.role}',
            onTap: () => showReviewInterestSheet(context, asId: asId),
          ),
        ],
      ),
    );
  }
}

class _ThreadRow extends ConsumerWidget {
  const _ThreadRow(this.c);

  final Conversation c;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final isOrg = catalog.isOrg(c.withId);
    final name = catalog.ownerName(c.withId);
    final verified = isOrg && catalog.org(c.withId).verified;
    final last = c.messages.isEmpty ? null : c.messages.last;
    final unread = c.unread > 0;
    final action = c.action;
    final showAction =
        action != null && !ref.watch(quickRepliedProvider).contains(c.id);

    return Pressable(
      scale: 0.99,
      semanticLabel: unread ? '$name, unread' : name,
      // On a desktop the chat opens beside the list (its page shows the
      // list too). It's opened on top of the app, never in its place:
      // replacing the app would close its live connection, and messages
      // would stop arriving. Another chat swaps for the open one.
      onTap: () {
        final to = Paths.conversation(c.id);
        if (!Desktop.of(context)) {
          context.push(to);
          return;
        }
        final top = GoRouter.of(
          context,
        ).routerDelegate.currentConfiguration.last.matchedLocation;
        if (top == to) return;
        top.startsWith('/conversation/')
            ? context.pushReplacement(to)
            : context.push(to);
      },
      onLongPress: () => showConversationOptions(context, ref, c),
      child: _RowLayout(
        thumb: _ProfileSquare(c.withId),
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _title,
                      ),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 5),
                      const VerifiedBadge(),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(c.updated, style: AppText.meta),
            ],
          ),
          Text(
            '${last?.fromMe ?? false ? 'You: ' : ''}${last == null ? 'New conversation' : previewOf(last.line)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              color: unread ? AppColors.text : AppColors.text2,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                if (unread) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    '${c.context.label} · ${c.context.detail.split(' · ').last}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.meta,
                  ),
                ),
              ],
            ),
          ),
          if (showAction)
            _ActionButton(
              label: action.label,
              onTap: () {
                ref
                    .read(conversationsProvider.notifier)
                    .send(c.id, action.reply);
                ref.read(quickRepliedProvider.notifier).add(c.id);
                showToast(
                  context,
                  'Sent',
                  above:
                      GlassTabBar.clearance +
                      MediaQuery.paddingOf(context).bottom -
                      16,
                );
              },
            ),
        ],
      ),
    );
  }
}

const _title = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w600,
  height: 1.3,
);

/// Thumb on the left, text column on the right (`.thread`).
class _RowLayout extends StatelessWidget {
  const _RowLayout({required this.thumb, required this.children});

  final Widget thumb;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          thumb,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

/// 56px rounded still with a 28px avatar tucked at its corner (`.thumb`).
class _Thumb extends StatelessWidget {
  const _Thumb({required this.media, required this.badge});

  final Media? media;
  final Widget badge;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      // Same width as a chat's photo, so the text lines up with the rows
      // below. The avatar overhangs the box, into the gap.
      dimension: 56,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.m),
            child: SizedBox.square(dimension: 56, child: AppPhoto(media)),
          ),
          Positioned(
            left: 34,
            top: 34,
            child: DecoratedBox(
              // 2px ring in the page colour separates it from the still.
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: AppColors.bg, spreadRadius: 2)],
              ),
              child: badge,
            ),
          ),
        ],
      ),
    );
  }
}

/// Who the chat is with, as a rounded square: their profile photo, or
/// their initials when they have none (a production's mark).
class _ProfileSquare extends ConsumerWidget {
  const _ProfileSquare(this.id);

  final String id;

  static const _size = 56.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    if (catalog.isOrg(id)) {
      return OrgMark(
        catalog.org(id).initials,
        logo: catalog.org(id).logo,
        size: _size,
      );
    }
    final p = catalog.person(id);
    final online = ref.watch(onlineProvider(id)).value ?? false;
    final square = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.m),
      child: SizedBox.square(
        dimension: _size,
        child: p.photo != null
            ? AppPhoto(p.photo)
            : ColoredBox(
                color: AppColors.fillStrong,
                child: Center(
                  child: Text(
                    p.initials,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text2,
                    ),
                  ),
                ),
              ),
      ),
    );
    if (!online) return square;
    // A green dot at the corner while they're in the app.
    return Semantics(
      label: 'Online',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          square,
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: AppColors.available,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.bg, width: 3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small outlined pill under a row (`.thread-action`).
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.onTap,
    this.semanticLabel,
  });

  final String label;
  final String? semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The 34-point pill sits in a 48-point-tall tap area.
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Pressable(
        semanticLabel: semanticLabel ?? label,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(widthFactor: 1, child: _pill()),
        ),
      ),
    );
  }

  Widget _pill() => Container(
    height: 34,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: AppColors.bg,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      border: Border.all(color: AppColors.btnEdge),
    ),
    // Hug the label rather than fill the column.
    child: Center(
      widthFactor: 1,
      child: Text(
        label,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 48),
      child: Column(
        children: [
          Text('No conversations', style: AppText.sectionTitle),
          SizedBox(height: 6),
          Text(
            'Message someone from their profile, or start one here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
          ),
        ],
      ),
    );
  }
}

/// You | each house | All (`.inbox-who`).
class _WhoSwitch extends ConsumerWidget {
  const _WhoSwitch({required this.houses, required this.who});

  final List<Membership> houses;
  final String who;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final convos = ref.watch(conversationsProvider);
    final options = [
      ('self', 'You'),
      for (final m in houses) (m.orgId, c.org(m.orgId).name.split(' ').first),
      ('all', 'All'),
    ];
    bool unread(String id) => convos.any(
      (t) => t.unread > 0 && (id == 'all' || (t.asId ?? 'self') == id),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        0,
        AppSpace.gutter,
        12,
      ),
      child: Container(
        height: 42,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.fill,
          borderRadius: BorderRadius.circular(AppRadii.m),
        ),
        child: Row(
          children: [
            for (final (id, label) in options)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: id == who,
                  label: id == 'self' ? 'You' : label,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: TapDetector(
                      onTap: () => ref.read(inboxWhoProvider.notifier).set(id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: id == who ? AppColors.bg : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          boxShadow: id == who
                              ? const [
                                  BoxShadow(
                                    color: Color(0x1406141B),
                                    offset: Offset(0, 1),
                                    blurRadius: 3,
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: id == who
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: id == who
                                      ? AppColors.text
                                      : AppColors.text2,
                                ),
                              ),
                            ),
                            if (id != who && unread(id)) ...[
                              const SizedBox(width: 5),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: AppColors.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
