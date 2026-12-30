import '../../../core/widgets/link_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_photo.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/save_button.dart';
import '../../../core/widgets/stars.dart';
import '../../../data/catalog.dart';
import '../../../data/models.dart';
import '../../../data/sample_data.dart';
import '../../detail/project_screen.dart';
import '../../shared/report_sheet.dart';
import '../discover_data.dart';
import '../../../core/widgets/key_tap.dart';

TextStyle get _meta =>
    TextStyle(fontSize: 15, height: 1.35, color: AppColors.text2);
const _itemTitle = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w600,
  height: 1.3,
);

/// Event "ticket" with a date tile or cover (`.ev-ticket.ev-discovery-card`).
class EventTicket extends ConsumerWidget {
  const EventTicket({required this.event, this.onTap, super.key});

  final AppEvent event;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = event;
    final host = ref.watch(catalogProvider).ownerName(e.hostId);
    final metaStyle = TextStyle(
      fontSize: 13,
      height: 1.4,
      color: AppColors.text2,
    );
    final cover = e.type == EventType.screening
        ? AppPhoto(e.media)
        : ColoredBox(
            color: Color.lerp(AppColors.surface2, AppColors.action, 0.1)!,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${e.start.day}',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                    letterSpacing: -0.26,
                  ),
                ),
                Text(
                  Fmt.monthShort(e.start),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.l),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Pressable(
              scale: 0.985,
              onTap: onTap ?? () => context.push(Paths.event(event.id)),
              semanticLabel: '${e.title}. ${Fmt.dayDateTime(e.start)}',
              child: Row(
                children: [
                  Container(
                    width: 72,
                    height: 96,
                    margin: const EdgeInsets.all(12).copyWith(right: 0),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: cover,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.type.kindLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                              color: AppColors.accent,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            e.title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(Fmt.dayDateTime(e.start), style: metaStyle),
                          Text('${e.city} · $host', style: metaStyle),
                          Text('Free · Places by request', style: metaStyle),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 2),
            child: SaveButton(id: e.id, label: e.title),
          ),
        ],
      ),
    );
  }
}

/// Opportunity list row with a 72px thumbnail (`.rrow`).
class OpportunityListRow extends ConsumerWidget {
  const OpportunityListRow({required this.opportunity, this.onTap, super.key});

  final Opportunity opportunity;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final o = opportunity;
    final isCollab = o.kind == OpportunityKind.collab;
    final fact = isCollab
        ? [
            'Collaboration',
            o.city,
            o.compensation.split(' · ').first,
          ].join(' · ')
        : '${o.city} · ${o.compensation}';

    // Collaborations and roles on independent projects come from a person.
    final byline = isCollab || o.orgId == null
        ? Row(
            children: [
              Avatar(
                c.person(o.authorId ?? '').photo,
                size: 20,
                initials: c.person(o.authorId ?? '').initials,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  c.person(o.authorId ?? '').name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _meta.copyWith(color: AppColors.text),
                ),
              ),
            ],
          )
        : Row(
            children: [
              Flexible(
                child: Text(
                  c.org(o.orgId!).name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _meta.copyWith(color: AppColors.text),
                ),
              ),
              const SizedBox(width: 5),
              const VerifiedBadge(),
            ],
          );

    return Pressable(
      scale: 0.985,
      onTap: onTap ?? () => context.push(Paths.opportunity(opportunity.id)),
      semanticLabel: o.role,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.m),
              child: SizedBox.square(dimension: 72, child: AppPhoto(o.media)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    o.role,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _itemTitle,
                  ),
                  byline,
                  Text(
                    fact,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _meta,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Person list row with facts and a Follow button (`.prow`).
class PersonListRow extends ConsumerWidget {
  const PersonListRow({
    required this.person,
    this.onTap,
    this.forRole,
    super.key,
  });

  final Person person;
  final VoidCallback? onTap;

  /// Acting as a house: the role this person fits ("For Gaffer").
  final String? forRole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = person;
    final credits = ref.watch(catalogProvider).verifiedCredits(p.id);
    final following = ref.watch(
      followingProvider.select((s) => s.contains(p.id)),
    );
    final facts = [
      if (p.availableFrom != null)
        'Open to work from ${p.availableFrom}'
      else if (p.openToWork)
        'Open to work',
    ];

    return Pressable(
      scale: 0.985,
      onTap: onTap ?? () => context.push(Paths.person(person.id)),
      semanticLabel: p.name,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Avatar(p.photo, size: 48, initials: p.initials),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: _itemTitle),
                  Text(
                    [p.role, p.city].where((s) => s.isNotEmpty).join(' · '),
                    style: _meta,
                  ),
                  if (forRole != null)
                    Text(
                      'For $forRole',
                      style: _meta.copyWith(
                        color: AppColors.text,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (facts.isNotEmpty || credits > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          for (final f in facts) Text(f, style: _meta),
                          if (credits > 0)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.circleCheck,
                                  size: 13,
                                  color: AppColors.text2,
                                ),
                                const SizedBox(width: 3),
                                // A narrow column (the website's side
                                // cards) cuts it short rather than spill.
                                Flexible(
                                  child: Text(
                                    '$credits verified credit${credits == 1 ? '' : 's'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _meta,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            FollowButton(
              following: following,
              name: p.name,
              onTap: () => ref.read(followingProvider.notifier).toggle(p.id),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small pill button: "Follow" or "✓ Following" (`.btn--s`).
class FollowButton extends StatelessWidget {
  const FollowButton({
    required this.following,
    required this.name,
    required this.onTap,
    super.key,
  });

  final bool following;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: following ? 'Following $name' : 'Follow $name',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: following ? AppColors.actionTint : AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: following ? null : Border.all(color: AppColors.btnEdge),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (following) ...[
                  Icon(LucideIcons.check, size: 16, color: AppColors.selected),
                  const SizedBox(width: 6),
                ],
                Text(
                  following ? 'Following' : 'Follow',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Poster with title, owner and stage or rating (`.poster-item`).
class PosterItem extends ConsumerWidget {
  const PosterItem({required this.project, this.onTap, super.key});

  final Project project;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final p = project;
    final reviews = c.reviews(p.id);
    final hiring = c.hiringCount(p);

    return Pressable(
      onTap: onTap ?? () => context.push(Paths.project(project.id)),
      semanticLabel: p.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.m),
              child: AppPhoto(p.media),
            ),
          ),
          const SizedBox(height: 10),
          Text(p.title, style: _itemTitle),
          Row(
            children: [
              Flexible(
                child: Text(
                  c.projectOwnerName(p),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _meta,
                ),
              ),
              if (c.projectOwnerVerified(p)) ...[
                const SizedBox(width: 4),
                const VerifiedBadge(),
              ],
            ],
          ),
          if (reviews.isNotEmpty)
            ScoreLine(rating: c.rating(p.id), count: reviews.length)
          else
            Text(p.stage, style: _meta),
          if (hiring > 0)
            Text(
              'Hiring $hiring',
              style: _meta.copyWith(
                color: AppColors.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

/// "★ 4.1 · 9 ratings" (`.score-line`).
class ScoreLine extends StatelessWidget {
  const ScoreLine({required this.rating, required this.count, super.key});

  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '★ ${Fmt.rating(rating)}',
            style: TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
          TextSpan(text: ' · $count ratings'),
        ],
      ),
      style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.text2),
    );
  }
}

/// Small project card for the "All" rail (`.arail-project`).
class RailProject extends ConsumerWidget {
  const RailProject({required this.project, this.onTap, super.key});

  final Project project;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    return Pressable(
      onTap: onTap ?? () => context.push(Paths.project(project.id)),
      semanticLabel: project.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 128,
              height: 190,
              child: AppPhoto(project.media),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            project.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _itemTitle,
          ),
          Text(
            c.projectOwnerName(project),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _meta,
          ),
        ],
      ),
    );
  }
}

/// Post tile for the "All" rail: serif text or a photo (`.arail-post`).
class RailPost extends ConsumerWidget {
  const RailPost({required this.post, this.onTap, super.key});

  final Post post;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final author = ref.watch(catalogProvider).person(post.authorId);
    return Pressable(
      onTap: onTap ?? () => context.push(Paths.post(post.id)),
      semanticLabel: '${author.name}: ${post.text}',
      child: Container(
        width: 132,
        height: 176,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.tint,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.hairline),
        ),
        child: post.isText
            ? Padding(
                // Like CSS overflow:hidden on the card: text may run into the
                // bottom padding and is clipped at the card's edge.
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                child: Text(
                  post.text,
                  overflow: TextOverflow.visible,
                  // Force CSS-like 1.2 line boxes; the serif face is taller than
                  // Flutter expects and would otherwise lose the last line.
                  strutStyle: const StrutStyle(
                    fontFamily: AppText.serif,
                    fontSize: 18,
                    height: 1.2,
                    forceStrutHeight: true,
                  ),
                  style: const TextStyle(
                    fontFamily: AppText.serif,
                    fontSize: 18,
                    height: 1.2,
                  ),
                ),
              )
            : AppPhoto(post.media.first),
      ),
    );
  }
}

/// Masonry tile in the Posts view (`.pm-tile`).
class MasonryTile extends ConsumerWidget {
  const MasonryTile({required this.post, this.onTap, super.key});

  final Post post;
  final VoidCallback? onTap;

  static const _lightPanels = [
    [Color(0xFFE8E6F4), Color(0xFFF1EEF6)],
    [Color(0xFFF6E3DF), Color(0xFFF5ECE8)],
    [Color(0xFFDFE8EA), Color(0xFFECF1F2)],
    [Color(0xFFE9E9ED), Color(0xFFF3F3F5)],
  ];
  static const _darkPanels = [
    [Color(0xFF22212B), Color(0xFF1B1A21)],
    [Color(0xFF2A2120), Color(0xFF211B1A)],
    [Color(0xFF1E2427), Color(0xFF181C1E)],
    [Color(0xFF222226), Color(0xFF1A1A1D)],
  ];
  static List<List<Color>> get _panels =>
      AppColors.dark ? _darkPanels : _lightPanels;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final author = ref.watch(catalogProvider).person(post.authorId);
    final label = post.isVideo
        ? '${author.name}, video: ${post.text}'
        : post.isSet
        ? '${author.name}, ${post.media.length} images: ${post.text}'
        : '${author.name}: ${post.text}';

    if (post.isText) {
      final panel = _panels[DiscoverData.textPanels[post.id] ?? 3];
      // A clean card: as wide as the column and at least square, so a
      // short post ("Abgg") reads as a tile, not a sliver. Longer text
      // makes it taller.
      return Pressable(
        onTap: onTap ?? () => context.push(Paths.post(post.id)),
        semanticLabel: label,
        child: LayoutBuilder(
          builder: (context, box) => Container(
            width: double.infinity,
            constraints: BoxConstraints(
              minHeight: box.maxWidth.isFinite ? box.maxWidth : 150,
            ),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.hairline),
              gradient: LinearGradient(
                begin: const Alignment(-0.34, -0.94), // 160deg
                end: const Alignment(0.34, 0.94),
                colors: panel,
              ),
            ),
            // The card is at least square: the name sits at its foot.
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post.text,
                    maxLines: 7,
                    overflow: TextOverflow.ellipsis,
                    strutStyle: const StrutStyle(
                      fontFamily: AppText.serif,
                      fontSize: 21,
                      height: 1.18,
                      forceStrutHeight: true,
                    ),
                    style: const TextStyle(
                      fontFamily: AppText.serif,
                      fontSize: 21,
                      height: 1.18,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Spacer(),
                  Text(
                    author.name,
                    style: TextStyle(fontSize: 12, color: AppColors.text2),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final media = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: post.isVideo ? 0.8 : post.aspect,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AppPhoto(post.media.first),
            if (post.isVideo || post.isSet)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: Color(0x8C06141B),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    post.isVideo
                        ? Icons.play_arrow_rounded
                        : LucideIcons.layers,
                    size: post.isVideo ? 18 : 15,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return Pressable(
      onTap: onTap ?? () => context.push(Paths.post(post.id)),
      semanticLabel: label,
      child: post.isSet
          // A stack of cards peeking out behind the first image (`.pm-media--set`).
          ? Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    left: 8,
                    right: -8,
                    top: -8,
                    bottom: 8,
                    child: _peek(AppColors.tint),
                  ),
                  Positioned.fill(
                    left: 4,
                    right: -4,
                    top: -4,
                    bottom: 4,
                    child: _peek(AppColors.sand),
                  ),
                  media,
                ],
              ),
            )
          : media,
    );
  }

  Widget _peek(Color color) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
    ),
  );
}

/// Large dark film card for "Out this Friday" (`.fri-card`).
class FreshFilmCard extends ConsumerWidget {
  const FreshFilmCard({
    required this.project,
    required this.quote,
    this.onTap,
    super.key,
  });

  final Project project;

  /// Null before anyone has written a review.
  final FilmReview? quote;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final p = project;
    final language = p.format.split(' · ').last;
    const white82 = Color(0xD1FFFFFF);

    return Pressable(
      scale: 0.985,
      onTap: onTap ?? () => context.push(Paths.project(project.id)),
      semanticLabel: p.title,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [
            BoxShadow(
              color: Color(0x8006141B),
              offset: Offset(0, 14),
              blurRadius: 28,
              spreadRadius: -16,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AppPhoto(p.media),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.3, 1],
                  colors: [Color(0x0006141B), Color(0xEB06141B)],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${c.projectOwnerName(p)} · $language',
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: white82,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '★ ${Fmt.rating(c.rating(p.id))}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(text: ' · ${c.reviews(p.id).length} ratings'),
                      ],
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      color: Colors.white,
                    ),
                  ),
                  if (quote case final quote?) ...[
                    const SizedBox(height: 6),
                    // `.fri-quote`: the author is inside the 3-line clamp, so
                    // a long quote pushes the name out of view.
                    Text.rich(
                      TextSpan(
                        text: '“${quote.text}”',
                        children: [
                          TextSpan(
                            text: '\n${c.person(quote.personId).name}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xB3FFFFFF),
                            ),
                          ),
                        ],
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: Color(0xEBFFFFFF),
                      ),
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

/// Numbered "Top rated" row with a small poster (`.rv-rank-row`).
class RankRow extends ConsumerWidget {
  const RankRow({
    required this.rank,
    required this.project,
    this.onTap,
    super.key,
  });

  final int rank;
  final Project project;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final p = project;
    return Pressable(
      scale: 0.985,
      onTap: onTap ?? () => context.push(Paths.project(project.id)),
      semanticLabel: p.title,
      child: Row(
        children: [
          SizedBox(
            width: 18,
            child: Text(
              '$rank',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.text3,
              ),
            ),
          ),
          const SizedBox(width: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 52,
              height: 52 * 4 / 3,
              child: AppPhoto(p.media),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
                Text('${c.projectOwnerName(p)} · ${p.year}', style: _meta),
                ScoreLine(
                  rating: c.rating(p.id),
                  count: c.reviews(p.id).length,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A written review with author, stars and age (`.rv-card`).
class ReviewCard extends ConsumerStatefulWidget {
  const ReviewCard({
    required this.review,
    required this.age,
    this.projectId,
    super.key,
  });

  final FilmReview review;
  final String age;

  /// The film, so the viewer can edit their own review from the card.
  final String? projectId;

  @override
  ConsumerState<ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<ReviewCard> {
  bool _showSpoiler = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.review;
    final who = ref.watch(catalogProvider).person(r.personId);
    final hidden = r.spoiler && !_showSpoiler;
    final own = r.personId == Sample.viewerId;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.l),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Pressable(
                  scale: 0.99,
                  onTap: () => context.push(Paths.person(who.id)),
                  semanticLabel: who.name,
                  child: Row(
                    children: [
                      Avatar(who.photo, size: 36, initials: who.initials),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              own ? 'You' : who.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                height: 1.4,
                              ),
                            ),
                            Text(
                              who.role,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _meta,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!own || widget.projectId != null)
                Semantics(
                  button: true,
                  excludeSemantics: true,
                  label: own
                      ? 'Edit your review'
                      : "More options for ${who.name}'s review",
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: TapDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => own
                          ? showRateSheet(context, widget.projectId!)
                          : showReportSheet(
                              context,
                              subject: "${who.name}'s review",
                              kind: ReportKind.review,
                              partyId: who.id,
                              itemType: 'review',
                              itemId: widget.projectId,
                            ),
                      child: SizedBox.square(
                        dimension: 40,
                        child: Icon(
                          own ? LucideIcons.pencil : LucideIcons.ellipsis,
                          size: 18,
                          color: AppColors.text2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              StarRating(r.stars),
              const SizedBox(width: 8),
              Text(widget.age, style: _meta),
            ],
          ),
          const SizedBox(height: 8),
          if (hidden)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: () => setState(() => _showSpoiler = true),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Contains spoilers · Show',
                    style: TextStyle(fontSize: 14, color: AppColors.text2),
                  ),
                ),
              ),
            )
          else
            LinkedText(r.text, style: const TextStyle(fontSize: 15, height: 1.45)),
        ],
      ),
    );
  }
}
