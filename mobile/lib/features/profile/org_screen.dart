import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/sample_data.dart';
import '../discover/discover_data.dart';
import '../discover/widgets/discover_tiles.dart';
import '../inbox/inbox_data.dart';
import '../shared/report_sheet.dart';
import 'widgets/profile_widgets.dart';

/// A production house's page (`org`).
class OrgScreen extends ConsumerStatefulWidget {
  const OrgScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<OrgScreen> createState() => _OrgScreenState();
}

class _OrgScreenState extends ConsumerState<OrgScreen> {
  final _scroll = ScrollController();
  final _hiringKey = GlobalKey();
  bool _compact = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final c = _scroll.offset > MediaQuery.sizeOf(context).height - 160;
      if (c != _compact) setState(() => _compact = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final org = c.org(widget.id);
    final following = ref.watch(followingProvider).contains(org.id);
    final projects = c.projects
        .where((p) => p.orgIds.contains(org.id))
        .toList();
    final making = projects.where((p) => !p.isReleased).toList();
    final made = projects.where((p) => p.isReleased).toList();
    final hiring = c.opportunities.where((o) => o.orgId == org.id).toList();
    final events =
        c.events.where((e) => e.hostId == org.id && !e.cancelled).toList()
          ..sort((a, b) => a.start.compareTo(b.start));

    // People credited on the house's work, with how many films each.
    final worked = <String, List<Credit>>{};
    for (final p in projects) {
      for (final cr in p.credits) {
        worked.putIfAbsent(cr.personId, () => []).add(cr);
      }
    }
    final workedIds = worked.keys.toList()
      ..sort((a, b) => worked[b]!.length.compareTo(worked[a]!.length));

    final media = MediaQuery.of(context);
    final heroH = media.size.height - 64;
    final now = making.firstOrNull;
    final blocked = ref.watch(blockedProvider).contains(org.id);

    void toggleFollow() => ref.read(followingProvider.notifier).toggle(org.id);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ProfileHero(
                        media: (now ?? projects.firstOrNull)?.media,
                        height: heroH,
                        alignment: Alignment.center,
                        child: HeroIdentity(
                          name: org.name,
                          verified: org.verified,
                          nameSize: 32,
                          mark: Column(
                            children: [
                              if (now != null) ...[
                                _NowPill(now),
                                const SizedBox(height: 22),
                              ],
                              Container(
                                width: 56,
                                height: 56,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.text,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: Text(
                                  org.initials,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          overline: 'Production house · ${org.city}',
                          lines: const [],
                          tagline: org.about,
                          stats: [
                            '${projects.length} projects',
                            '${worked.length} credited people',
                            '${hiring.length} open role${hiring.length == 1 ? '' : 's'}',
                          ].join(' · '),
                          actions: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: HeroButton(
                                      following ? 'Following' : 'Follow',
                                      solid: !following,
                                      icon: following
                                          ? LucideIcons.check
                                          : null,
                                      onTap: toggleFollow,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: HeroButton(
                                      'Open roles',
                                      solid: false,
                                      onTap: _toHiring,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              GestureDetector(
                                onTap: () => _scroll.animateTo(
                                  heroH - 80,
                                  duration: const Duration(milliseconds: 400),
                                  curve: Curves.easeOutCubic,
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Explore work',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xDBFFFFFF),
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(
                                      LucideIcons.chevronDown,
                                      size: 14,
                                      color: Color(0xDBFFFFFF),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: heroH - 22),
                      child: ProfilePanel(
                        bottom: 40 + media.padding.bottom,
                        children: blocked
                            ? [
                                Text(
                                  'You blocked ${org.name}',
                                  style: AppText.sectionTitle,
                                ),
                                const SizedBox(height: 12),
                                AppButton(
                                  'Unblock',
                                  variant: ButtonVariant.outline,
                                  onTap: () => ref
                                      .read(blockedProvider.notifier)
                                      .unblock(org.id),
                                ),
                              ]
                            : [
                                if (making.isNotEmpty)
                                  PSection(
                                    title: 'Now making',
                                    top: 0,
                                    child: Column(
                                      children: [
                                        for (final p in making)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 12,
                                            ),
                                            child: _MakingCard(p),
                                          ),
                                      ],
                                    ),
                                  ),
                                if (made.isNotEmpty)
                                  PSection(
                                    title: 'Made by us',
                                    top: making.isEmpty ? 0 : 32,
                                    child: SizedBox(
                                      height: 266,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        clipBehavior: Clip.none,
                                        itemCount: made.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(width: 12),
                                        itemBuilder: (_, i) =>
                                            _MadePoster(made[i]),
                                      ),
                                    ),
                                  ),
                                if (hiring.isNotEmpty)
                                  KeyedSubtree(
                                    key: _hiringKey,
                                    child: PSection(
                                      title: 'Hiring · ${hiring.length}',
                                      child: Column(
                                        children: [
                                          for (final (i, o)
                                              in hiring.indexed) ...[
                                            if (i > 0)
                                              const Divider(
                                                height: 1,
                                                color: AppColors.line,
                                              ),
                                            OpportunityListRow(
                                              opportunity: o,
                                              onTap: () => context.push(
                                                Paths.opportunity(o.id),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                if (workedIds.isNotEmpty)
                                  PSection(
                                    title: 'Worked with',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          height: 112,
                                          child: ListView.separated(
                                            scrollDirection: Axis.horizontal,
                                            clipBehavior: Clip.none,
                                            itemCount: workedIds.length,
                                            separatorBuilder: (_, _) =>
                                                const SizedBox(width: 8),
                                            itemBuilder: (_, i) {
                                              final id = workedIds[i];
                                              final n = worked[id]!.length;
                                              return _WorkedWith(
                                                personId: id,
                                                line: n > 1
                                                    ? '$n films'
                                                    : worked[id]!.first.role,
                                              );
                                            },
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            const Icon(
                                              LucideIcons.circleCheck,
                                              size: 13,
                                              color: AppColors.verified,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              '${worked.length} people accepted credits on our work',
                                              style: const TextStyle(
                                                fontSize: 15,
                                                color: AppColors.text2,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                if (events.isNotEmpty)
                                  PSection(
                                    title: 'Upcoming events',
                                    child: Column(
                                      children: [
                                        for (final e in events)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            child: EventTicket(
                                              event: e,
                                              onTap: () => context.push(
                                                Paths.event(e.id),
                                              ),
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
            ],
          ),
          if (!_compact)
            Positioned(
              top: media.padding.top + 6,
              left: 16,
              right: 16,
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
                      label: org.name,
                      path: Paths.org(org.id),
                    ),
                  ),
                  const SizedBox(width: 6),
                  FloatBtn(
                    LucideIcons.ellipsis,
                    label: 'More options',
                    onTap: () => showPartyMoreSheet(context, ref, id: org.id),
                  ),
                ],
              ),
            ),
          IgnorePointer(
            ignoring: !_compact,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: _compact ? 1 : 0,
              child: Container(
                padding: EdgeInsets.only(top: media.padding.top),
                decoration: const BoxDecoration(
                  color: AppColors.bg,
                  border: Border(bottom: BorderSide(color: AppColors.line)),
                ),
                child: SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: BackBtn(),
                      ),
                      Expanded(
                        child: Text(
                          org.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      AppButton(
                        following ? 'Following' : 'Follow',
                        size: ButtonSize.s,
                        variant: following
                            ? ButtonVariant.outline
                            : ButtonVariant.primary,
                        onTap: toggleFollow,
                      ),
                      IconBtn(
                        LucideIcons.ellipsis,
                        label: 'More options',
                        onTap: () =>
                            showPartyMoreSheet(context, ref, id: org.id),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toHiring() {
    final ctx = _hiringKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    }
  }
}

/// "Now making · Neela Akasham · Pre-production" over the hero.
class _NowPill extends StatelessWidget {
  const _NowPill(this.p);

  final Project p;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      decoration: BoxDecoration(
        color: const Color(0x59000000),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: const Color(0x38FFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: const Text(
              'Now making',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '${p.title} · ${p.stage}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MakingCard extends ConsumerWidget {
  const _MakingCard(this.p);

  final Project p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(catalogProvider).hiringCount(p);
    return Pressable(
      scale: 0.98,
      onTap: () => context.push(Paths.project(p.id)),
      child: Container(
        decoration: AppDecor.card(radius: AppRadii.l),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 180,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppPhoto(p.media),
                  Positioned(
                    top: 14,
                    left: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x8C000000),
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: Text(
                        p.stage,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.format,
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.text2,
                    ),
                  ),
                  if (roles > 0) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Divider(height: 1, color: AppColors.line),
                    ),
                    Text(
                      '$roles open role${roles == 1 ? '' : 's'}',
                      style: AppText.meta,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MadePoster extends StatelessWidget {
  const _MadePoster(this.p);

  final Project p;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => context.push(Paths.project(p.id)),
      semanticLabel: '${p.title}, ${p.format}',
      child: SizedBox(
        width: 144,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.s),
              child: SizedBox(
                height: 216,
                width: 144,
                child: AppPhoto(Sample.poster(p.id) ?? p.media),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              p.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            Text(
              p.format,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkedWith extends ConsumerWidget {
  const _WorkedWith({required this.personId, required this.line});

  final String personId;
  final String line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(catalogProvider).person(personId);
    return Pressable(
      onTap: () => context.openParty(ref, personId),
      semanticLabel: '${p.name}, $line',
      child: SizedBox(
        width: 80,
        child: Column(
          children: [
            Avatar(p.photo, size: 64, initials: p.initials),
            const SizedBox(height: 8),
            Text(
              p.name.split(' ').first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            Text(
              line,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.small,
            ),
          ],
        ),
      ),
    );
  }
}
