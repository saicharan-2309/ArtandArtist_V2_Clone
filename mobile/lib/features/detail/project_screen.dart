import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/media_viewer.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/save_button.dart';
import '../../core/widgets/stars.dart';
import '../../data/activity.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/saved.dart';
import '../../data/sample_data.dart';
import '../discover/widgets/discover_tiles.dart';
import '../shared/report_sheet.dart';
import '../create/independent_project_screen.dart';
import '../../shell/desktop.dart' show MouseDrag;
import '../../core/widgets/key_tap.dart';

// Ratings and the production stage: 4.5:1 on the page in both themes.
Color get _amber =>
    AppColors.dark ? const Color(0xFFE3A54A) : const Color(0xFF94560A);

/// A project's public page (`work`).
class ProjectScreen extends ConsumerStatefulWidget {
  const ProjectScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends ConsumerState<ProjectScreen> {
  final _scroll = ScrollController();
  final _rolesKey = GlobalKey();
  bool _compact = false;

  /// The sheet starts ~1.36 widths down, as in the prototype (559 at 411).
  double _heroH = 585;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final c = _scroll.offset > _heroH - 120;
      if (c != _compact) setState(() => _compact = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toRoles() {
    final ctx = _rolesKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final p = c.project(widget.id);
    // Not shared yet: only its owner and the house's members see it.
    final houses = {for (final m in ref.watch(membershipsProvider)) m.orgId};
    // Your own project, not shared yet: it has no public page to show, so
    // its workspace opens instead.
    if (!p.shared && p.ownerId == c.viewer.id && p.orgIds.isEmpty) {
      return IndependentProjectScreen(p.id);
    }
    if (!p.shared &&
        p.ownerId != c.viewer.id &&
        !p.orgIds.any(houses.contains)) {
      return PageScaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "This project isn't public",
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  "The production hasn't shared it on Art and Artist yet.",
                  textAlign: TextAlign.center,
                  style: AppText.meta,
                ),
              ],
            ),
          ),
        ),
      );
    }
    final media = MediaQuery.of(context);
    _heroH = (media.size.width * 1.36 + 26).clamp(420.0, 640.0);
    final saved = ref.watch(savedProvider).contains(p.id);
    final mine = ref.watch(myReviewsProvider)[p.id];
    final reviews = [
      ?mine,
      ...c
          .reviews(p.id)
          .where((r) => r.personId != Sample.viewerId || mine == null),
    ];
    final count = reviews.length;
    final avg = count == 0
        ? 0.0
        : reviews.map((r) => r.stars).reduce((a, b) => a + b) / count;
    final roles = c.opportunities
        .where(
          (o) => o.project == p.title || o.project.startsWith('${p.title} '),
        )
        .toList();
    final buzz = [
      ...c.reviews(p.id).where((r) => r.text.isNotEmpty && !r.spoiler),
    ]..sort((a, b) => b.stars.compareTo(a.stars));
    final stills = [?Sample.poster(p.id), ...p.stills];
    final owner = c.projectOwnerName(p);
    final ownerId = p.orgIds.isNotEmpty ? p.orgIds.first : p.ownerId!;
    final metaParts = p.format.split(' · ');
    final meta = [...metaParts, p.isReleased ? p.year : p.stage].join(' | ');

    Widget glassBtn(IconData icon, String label, VoidCallback onTap) =>
        Pressable(
          semanticLabel: label,
          scale: 0.9,
          onTap: onTap,
          // A 48-point target around the 44-point disc.
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: ClipOval(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0x6B121214),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0x2EFFFFFF)),
                    ),
                    child: Icon(icon, size: 18, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        );

    final ctaLabel = p.isReleased
        ? (mine == null ? 'Rate and review' : 'Edit your review')
        : roles.isNotEmpty
        ? 'See open roles · ${roles.length}'
        : null;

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
                    SizedBox(
                      height: _heroH,
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const ColoredBox(color: Colors.black),
                          AppPhoto(
                            Sample.poster(p.id) ?? p.media,
                            alignment: Alignment.topCenter,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      margin: EdgeInsets.only(top: _heroH - 26),
                      padding: EdgeInsets.fromLTRB(
                        AppSpace.gutter,
                        12,
                        AppSpace.gutter,
                        (ctaLabel == null ? 40 : 110) + media.padding.bottom,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(22),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x3806141B),
                            offset: Offset(0, -12),
                            blurRadius: 32,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 44,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 18),
                              decoration: BoxDecoration(
                                color: AppColors.hairline,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Text(
                            p.title,
                            style: const TextStyle(
                              fontSize: 31,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            meta,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: AppColors.text2,
                            ),
                          ),
                          if (p.isReleased && p.releaseDate != null)
                            Text(
                              'Released ${Fmt.date(p.releaseDate!)}',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.text3,
                              ),
                            ),
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: TapDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => context.openParty(ref, ownerId),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: Text.rich(
                                    TextSpan(
                                      text: 'By ',
                                      children: [
                                        TextSpan(
                                          text: owner,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.text,
                                          ),
                                        ),
                                        if (c.projectOwnerVerified(p))
                                          const WidgetSpan(
                                            alignment:
                                                PlaceholderAlignment.middle,
                                            child: Padding(
                                              padding: EdgeInsets.only(left: 4),
                                              child: VerifiedBadge(size: 13),
                                            ),
                                          ),
                                      ],
                                    ),
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: AppColors.text2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              border: Border.symmetric(
                                horizontal: BorderSide(color: AppColors.line),
                              ),
                            ),
                            child: p.isReleased
                                ? Row(
                                    children: [
                                      Icon(
                                        Icons.star_rounded,
                                        size: 16,
                                        color: _amber,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          count == 0
                                              ? 'No ratings yet'
                                              : '${Fmt.rating(avg)} · $count rating${count == 1 ? '' : 's'}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: _amber,
                                          ),
                                        ),
                                      ),
                                      // `.wp-pill`: 40 tall, 14px semibold.
                                      Pressable(
                                        semanticLabel: mine == null
                                            ? 'Rate'
                                            : 'Your rating',
                                        onTap: () =>
                                            showRateSheet(context, p.id),
                                        child: Container(
                                          height: 40,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.bg,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            border: Border.all(
                                              color: AppColors.line,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                LucideIcons.star,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                mine == null
                                                    ? 'Rate'
                                                    : 'Your rating',
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Text(
                                    'In ${p.stage.toLowerCase()}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _amber,
                                    ),
                                  ),
                          ),
                          if (p.ownerId == Sample.viewerId && p.orgIds.isEmpty)
                            _OwnerPanel(p),
                          if (p.logline.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              p.logline,
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.5,
                                color: AppColors.text2,
                              ),
                            ),
                          ],
                          if (!p.isReleased && roles.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Pressable(
                              scale: 0.98,
                              onTap: _toRoles,
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppColors.bg,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppColors.fillStrong,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: AppColors.text,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Text(
                                        '${roles.length}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.onText,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Hiring now',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            '${roles.length} open role${roles.length == 1 ? '' : 's'} on this project',
                                            style: AppText.meta,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      LucideIcons.chevronRight,
                                      size: 18,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          if (buzz.isNotEmpty) ...[
                            _H2(
                              'Buzz around this film',
                              action: (
                                'All reviews',
                                () => context.push(Paths.filmReviews(p.id)),
                              ),
                            ),
                            // As tall as the tallest card (`.wp-buzz`).
                            MouseDrag(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                clipBehavior: Clip.none,
                                child: IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final (i, r) in buzz.indexed) ...[
                                        if (i > 0) const SizedBox(width: 12),
                                        _BuzzCard(r),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (p.credits.isNotEmpty) ...[
                            const _H2('Cast and crew'),
                            Wrap(
                              runSpacing: 14,
                              children: [
                                for (final cr in p.credits)
                                  FractionallySizedBox(
                                    widthFactor: 0.5,
                                    child: _CreditPerson(cr),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: Icon(
                                    LucideIcons.circleCheck,
                                    size: 13,
                                    color: AppColors.verified,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Every credit issued by the production and accepted by the person',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.text2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (stills.length >= 2) ...[
                            const _H2('Posters and stills'),
                            _Stills(stills),
                          ],
                          if (roles.isNotEmpty) ...[
                            KeyedSubtree(
                              key: _rolesKey,
                              child: const _H2('Open roles'),
                            ),
                            for (final (i, o) in roles.indexed) ...[
                              if (i > 0)
                                Divider(height: 1, color: AppColors.line),
                              OpportunityListRow(
                                opportunity: o,
                                onTap: () =>
                                    context.push(Paths.opportunity(o.id)),
                              ),
                            ],
                          ],
                          const SizedBox(height: 24),
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: TapDetector(
                              onTap: () => showReportSheet(
                                context,
                                subject: p.title,
                                itemType: 'project',
                                itemId: p.id,
                              ),
                              child: Text(
                                'Report this project',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.text2,
                                  decoration: TextDecoration.underline,
                                ),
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
          // Compact title bar once the poster scrolls away.
          IgnorePointer(
            ignoring: !_compact,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: _compact ? 1 : 0,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    height: media.padding.top + 64,
                    color: const Color(0xB3101012),
                    alignment: Alignment.bottomCenter,
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(
                      p.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: media.padding.top + 6,
            left: 14,
            right: 14,
            child: Row(
              children: [
                glassBtn(LucideIcons.chevronLeft, 'Back', () => context.pop()),
                const Spacer(),
                glassBtn(
                  saved ? Icons.bookmark : LucideIcons.bookmark,
                  saved ? 'Saved' : 'Save',
                  () {
                    toggleSaved(context, ref, p.id);
                  },
                ),
                const SizedBox(width: 4),
                glassBtn(
                  LucideIcons.share,
                  'Share',
                  () => showShareSheet(
                    context,
                    ref,
                    label: p.title,
                    path: Paths.project(p.id),
                  ),
                ),
              ],
            ),
          ),
          if (ctaLabel != null)
            Positioned(
              left: AppSpace.gutter,
              right: AppSpace.gutter,
              bottom: 18 + media.padding.bottom,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppRadii.pill),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x59000000),
                      offset: Offset(0, 8),
                      blurRadius: 22,
                    ),
                  ],
                ),
                child: AppButton(
                  ctaLabel,
                  size: ButtonSize.l,
                  fontSize: 15,
                  expand: true,
                  onTap: p.isReleased
                      ? () => showRateSheet(context, p.id)
                      : _toRoles,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _H2 extends StatelessWidget {
  const _H2(this.text, {this.action});

  final String text;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 32, bottom: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          if (action != null)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: action!.$2,
                child: Text(
                  action!.$1,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BuzzCard extends ConsumerWidget {
  const _BuzzCard(this.r);

  final FilmReview r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(catalogProvider).person(r.personId);
    return Pressable(
      scale: 0.98,
      onTap: () => context.openParty(ref, p.id),
      // `.wp-buzz-card`: min(260, 68%) wide, at least 172 tall.
      child: Container(
        width: ((MediaQuery.sizeOf(context).width - AppSpace.gutter * 2) * 0.68)
            .clamp(0.0, 260.0),
        constraints: const BoxConstraints(minHeight: 172),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '★' * r.stars.round(),
              style: TextStyle(fontSize: 18, color: _amber, height: 1.4),
            ),
            const SizedBox(height: 8),
            Text(
              '“${r.text}”',
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${p.name} · ${p.role}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.text2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreditPerson extends ConsumerWidget {
  const _CreditPerson(this.cr);

  final Credit cr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(catalogProvider).person(cr.personId);
    return Pressable(
      scale: 0.97,
      onTap: () => context.openParty(ref, p.id),
      child: Row(
        children: [
          Avatar(p.photo, size: 52, initials: p.initials),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  cr.role,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: AppColors.text2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The prototype's bento: two tiles side by side, or a lead tile spanning
/// two rows beside two smaller ones, then the rest in rows of three squares.
class _Stills extends StatelessWidget {
  const _Stills(this.items);

  final List<Media> items;

  @override
  Widget build(BuildContext context) {
    Widget tile(int i) => Pressable(
      scale: 0.97,
      onTap: () => openMediaViewer(context, items: items, index: i),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox.expand(child: AppPhoto(items[i])),
      ),
    );
    const gap = 10.0;
    final lead = items.length >= 3
        ? AspectRatio(
            aspectRatio: 1.08,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 2, child: tile(0)),
                const SizedBox(width: gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: tile(1)),
                      const SizedBox(height: gap),
                      Expanded(child: tile(2)),
                    ],
                  ),
                ),
              ],
            ),
          )
        : AspectRatio(
            aspectRatio: 1.5,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tile(0)),
                const SizedBox(width: gap),
                Expanded(child: tile(1)),
              ],
            ),
          );
    final rest = items.length > 3 ? items.length - 3 : 0;
    return Column(
      children: [
        lead,
        for (var r = 0; r < (rest + 2) ~/ 3; r++) ...[
          const SizedBox(height: gap),
          Row(
            children: [
              for (var k = 0; k < 3; k++) ...[
                if (k > 0) const SizedBox(width: gap),
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: 3 + r * 3 + k < items.length
                        ? tile(3 + r * 3 + k)
                        : const SizedBox(),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// Stars and an optional short review (`review`).
/// [stars] preselects a rating tapped on a film card.
Future<void> showRateSheet(
  BuildContext context,
  String projectId, {
  int? stars,
}) => showAppSheet<void>(
  context,
  title: 'Your review',
  builder: (_) =>
      _RateBody(projectId: projectId, outer: context, initial: stars),
);

class _RateBody extends ConsumerStatefulWidget {
  const _RateBody({required this.projectId, required this.outer, this.initial});

  final String projectId;
  final BuildContext outer;
  final int? initial;

  @override
  ConsumerState<_RateBody> createState() => _RateBodyState();
}

class _RateBodyState extends ConsumerState<_RateBody> {
  /// Reviews are timed in hours after release; a new one is "now".
  int _sinceRelease() {
    final r = ref.read(catalogProvider).project(widget.projectId).releaseDate;
    return r == null ? 82 : Sample.now.difference(r).inHours;
  }

  late final FilmReview? _existing = ref.read(
    myReviewsProvider,
  )[widget.projectId];
  late int _stars =
      _existing?.stars.round() ??
      (ref
              .read(catalogProvider)
              .viewerReview(widget.projectId)
              ?.stars
              .round() ??
          widget.initial ??
          0);
  late final _text = TextEditingController(
    text:
        _existing?.text ??
        ref.read(catalogProvider).viewerReview(widget.projectId)?.text ??
        '',
  );
  late bool _spoiler = _existing?.spoiler ?? false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(catalogProvider).project(widget.projectId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          p.title,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++)
              Semantics(
                button: true,
                label: '$i star${i == 1 ? '' : 's'}',
                selected: i <= _stars,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: TapDetector(
                    onTap: () => setState(() => _stars = i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(
                        Icons.star_rounded,
                        size: 36,
                        color: i <= _stars
                            ? AppColors.star
                            : AppColors.fillStrong,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            'Review (optional)',
            style: TextStyle(fontSize: 13, color: AppColors.text2),
          ),
        ),
        TextField(
          controller: _text,
          maxLength: 280,
          maxLines: 4,
          minLines: 3,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 17, height: 1.4),
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            fillColor: AppColors.fill,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.m),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        // Characters left, red near the limit (`.rv-count`).
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${280 - _text.text.length}',
              style: AppText.meta.copyWith(
                color: 280 - _text.text.length < 20 ? AppColors.danger : null,
              ),
            ),
          ),
        ),
        if (_text.text.trim().isNotEmpty)
          SizedBox(
            height: 44,
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Contains spoilers',
                    style: TextStyle(fontSize: 15),
                  ),
                ),
                AppToggle(
                  value: _spoiler,
                  onChanged: (v) => setState(() => _spoiler = v),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        AppButton(
          _existing == null ? 'Post' : 'Save',
          size: ButtonSize.l,
          expand: true,
          onTap: _stars == 0
              ? null
              : () {
                  ref
                      .read(myReviewsProvider.notifier)
                      .save(
                        widget.projectId,
                        FilmReview(
                          personId: Sample.viewerId,
                          stars: _stars.toDouble(),
                          text: _text.text.trim(),
                          hoursAgo: _sinceRelease(),
                          spoiler: _spoiler && _text.text.trim().isNotEmpty,
                        ),
                      );
                  Navigator.pop(context);
                  showToast(
                    widget.outer,
                    _existing == null ? 'Review posted' : 'Review updated',
                  );
                },
        ),
        if (_existing != null) ...[
          const SizedBox(height: 10),
          Center(
            child: AppButton(
              'Delete review',
              size: ButtonSize.l,
              expand: true,
              variant: ButtonVariant.outline,
              onTap: () {
                ref.read(myReviewsProvider.notifier).delete(widget.projectId);
                Navigator.pop(context);
                showToast(widget.outer, 'Review deleted');
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Your own shared project: its roles, people and details are run from
/// its workspace.
class _OwnerPanel extends StatelessWidget {
  const _OwnerPanel(this.p);

  final Project p;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: AppButton(
        'Open in your workspace',
        variant: ButtonVariant.secondary,
        expand: true,
        onTap: () => context.push(Paths.myProject(p.id)),
      ),
    );
  }
}
