import '../../../core/theme/text_fit.dart';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_photo.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/save_button.dart';
import '../../../core/widgets/snap_physics.dart';
import '../../../core/widgets/stars.dart';
import '../../../data/models.dart';
import '../../../shell/desktop.dart' show MouseDrag;
import '../home_feed.dart';
import '../../../core/widgets/key_tap.dart';

/// Horizontal rail with gutter padding and snapping (`.ccards`, `.csoon` …).
class Rail extends StatelessWidget {
  const Rail({
    required this.itemWidth,
    required this.height,
    required this.children,
    this.gap = 12,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpace.gutter,
      2,
      AppSpace.gutter,
      6,
    ),
    super.key,
  });

  final double itemWidth;
  final double height;
  final double gap;
  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height + padding.vertical,
      child: MouseDrag(
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          physics: SnapPhysics(extent: itemWidth + gap),
          padding: padding,
          itemCount: children.length,
          separatorBuilder: (_, _) => SizedBox(width: gap),
          itemBuilder: (_, i) => SizedBox(width: itemWidth, child: children[i]),
        ),
      ),
    );
  }
}

/// A rail that knows which card is nearest the middle; the others sit
/// at 94% (`.csoon-card` / `.is-centred`).
class CentredRail extends StatefulWidget {
  const CentredRail({
    required this.itemWidth,
    required this.height,
    required this.count,
    required this.itemBuilder,
    this.gap = 12,
    super.key,
  });

  final double itemWidth;
  final double height;
  final double gap;
  final int count;
  final Widget Function(BuildContext context, int index) itemBuilder;

  @override
  State<CentredRail> createState() => _CentredRailState();
}

class _CentredRailState extends State<CentredRail> {
  final _scroll = ScrollController();
  int _centred = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_update);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _update() {
    final p = _scroll.position;
    final middle = p.pixels + p.viewportDimension / 2;
    var best = 0;
    var dist = double.infinity;
    for (var i = 0; i < widget.count; i++) {
      final c =
          AppSpace.gutter +
          i * (widget.itemWidth + widget.gap) +
          widget.itemWidth / 2;
      final d = (c - middle).abs();
      if (d < dist) (best, dist) = (i, d);
    }
    if (best != _centred) setState(() => _centred = best);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height + 8,
      child: MouseDrag(
        child: ListView.separated(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          physics: SnapPhysics(extent: widget.itemWidth + widget.gap),
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            2,
            AppSpace.gutter,
            6,
          ),
          itemCount: widget.count,
          separatorBuilder: (_, _) => SizedBox(width: widget.gap),
          itemBuilder: (context, i) => SizedBox(
            width: widget.itemWidth,
            child: AnimatedScale(
              scale: i == _centred ? 1 : 0.94,
              duration: const Duration(milliseconds: 300),
              curve: const Cubic(0.22, 1, 0.36, 1),
              child: widget.itemBuilder(context, i),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opportunity row with thumbnail and save (`.dh-irow`).
class OpportunityRow extends StatelessWidget {
  const OpportunityRow({
    required this.opportunity,
    required this.owner,
    this.onTap,
    this.wrapRole = false,
    super.key,
  });

  final Opportunity opportunity;
  final String owner;
  final VoidCallback? onTap;

  /// In a narrow column: a smaller photo, every line may take two lines and
  /// the row grows to fit, rather than cutting words off.
  final bool wrapRole;

  @override
  Widget build(BuildContext context) {
    final o = opportunity;
    final fact = [
      if (o.closesInDays case final d?)
        switch (d) {
          <= 0 => 'Closes today',
          1 => 'Closes tomorrow',
          _ => 'Closes in $d days',
        },
      if (o.paid) 'Paid',
      o.city.split(' & ').first,
    ].join(' · ');
    const ellipsis = TextOverflow.ellipsis;

    final rowHeight = 84 * textGrow(context);
    return Container(
      height: wrapRole ? null : rowHeight,
      constraints: wrapRole ? BoxConstraints(minHeight: rowHeight) : null,
      decoration: AppDecor.card(),
      padding: const EdgeInsets.only(right: 4),
      child: Row(
        children: [
          Expanded(
            child: Pressable(
              onTap: onTap,
              semanticLabel: '${o.role}, ${o.project}',
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox.square(
                        dimension: wrapRole ? 48 : 64,
                        child: AppPhoto(o.media),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.role,
                            maxLines: wrapRole ? 2 : 1,
                            overflow: ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            '${o.project} · $owner',
                            maxLines: wrapRole ? 2 : 1,
                            overflow: ellipsis,
                            style: AppText.meta,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            fact,
                            maxLines: wrapRole ? 2 : 1,
                            overflow: ellipsis,
                            style: AppText.meta.copyWith(
                              color: AppColors.text,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SaveButton(id: o.id, label: o.role),
        ],
      ),
    );
  }
}

/// "Explore by craft" object card (`.xcraft`).
class CraftCard extends StatelessWidget {
  const CraftCard({
    required this.label,
    required this.object,
    required this.tone,
    this.onTap,
    super.key,
  });

  final String label;
  final String object;
  final int tone;
  final VoidCallback? onTap;

  static const _lightTones = [
    Color(0xFFDFE6EA),
    Color(0xFFE5E1EE),
    Color(0xFFE2EBE6),
    Color(0xFFEFE3E1),
  ];
  static const _darkTones = [
    Color(0xFF1E2326),
    Color(0xFF221F27),
    Color(0xFF1E2421),
    Color(0xFF26201F),
  ];
  static List<Color> get _tones => AppColors.dark ? _darkTones : _lightTones;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: '$label: see work',
      child: Container(
        decoration: AppDecor.card(radius: 22).copyWith(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.surface, _tones[tone % 4]],
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              left: 10,
              right: 10,
              top: 14,
              // One line: long crafts ("Production design") and large system
              // text shrink to fit rather than breaking a word.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: Center(
                child: Image.asset(
                  Media.asset('crafts/$object'),
                  width: 104,
                  height: 104,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Network digest card with three or four rows (`.ccard`).
class NetworkCardView extends StatelessWidget {
  const NetworkCardView({required this.card, this.onOpen, super.key});

  final NetworkCard card;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppDecor.card(radius: 20),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    Text(
                      card.subtitle,
                      style: AppText.meta.copyWith(height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: TapDetector(
                  onTap: onOpen,
                  child: SizedBox.square(
                    dimension: 32,
                    child: Icon(
                      LucideIcons.chevronRight,
                      size: 20,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          for (final row in card.rows) _NetworkRowView(row: row),
        ],
      ),
    );
  }
}

class _NetworkRowView extends StatelessWidget {
  const _NetworkRowView({required this.row});

  final NetworkRow row;

  @override
  Widget build(BuildContext context) {
    final round = row.shape == LeadShape.round;
    return Pressable(
      onTap: row.path == null ? null : () => context.push(row.path!),
      semanticLabel: row.text,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.fill,
                shape: round ? BoxShape.circle : BoxShape.rectangle,
                borderRadius: round ? null : BorderRadius.circular(14),
                border: Border.all(color: AppColors.hairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: AppPhoto(row.lead),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    row.meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.small,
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

/// Tall poster card for upcoming projects (`.csoon-card`).
class ComingSoonCard extends StatelessWidget {
  const ComingSoonCard({required this.item, this.onTap, super.key});

  final ComingSoon item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const sub = TextStyle(fontSize: 13, color: Color(0xD1FFFFFF), height: 1.4);
    return Pressable(
      scale: 0.985,
      onTap: onTap,
      semanticLabel: item.project.title,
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
            AppPhoto(item.project.media),
            const _BottomShade(),
            Positioned(
              left: 16,
              right: 16,
              bottom: 17,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.project.title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(item.when, style: sub),
                  if (item.followers?.isNotEmpty ?? false)
                    Text(item.followers!, style: sub),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Event card with photo, category and date (`.dh-event-card`).
class EventCard extends StatelessWidget {
  const EventCard({required this.event, this.onTap, super.key});

  final AppEvent event;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final e = event;
    return Container(
      decoration: AppDecor.card(radius: 18),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Pressable(
            scale: 0.985,
            onTap: onTap,
            semanticLabel:
                '${e.title}. ${Fmt.dayDateTime(e.start)}. ${e.city}. Free.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(aspectRatio: 4 / 3, child: AppPhoto(e.media)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(15, 13, 15, 15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.type.label,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 5),
                      SizedBox(
                        height: 46,
                        child: Text(
                          e.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(Fmt.dayDateTime(e.start), style: AppText.small),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Expanded(child: Text(e.city, style: AppText.small)),
                          const Text(
                            'Free',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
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
          Positioned(
            top: 4,
            right: 4,
            child: SaveButton(
              id: e.id,
              label: e.title,
              style: SaveStyle.floating,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dark film card with rating, a quote and the viewer's own rating (`.fcard`).
class FilmTalkCard extends StatelessWidget {
  const FilmTalkCard({
    required this.film,
    required this.quoteBy,
    required this.onRate,
    this.onTap,
    super.key,
  });

  final FilmTalk film;
  final Person quoteBy;

  /// Opens the review sheet: with stars chosen, or null to edit.
  final ValueChanged<int?> onRate;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A06141B),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
          BoxShadow(
            color: Color(0x7306141B),
            offset: Offset(0, 14),
            blurRadius: 28,
            spreadRadius: -14,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Pressable(
            scale: 0.985,
            onTap: onTap,
            semanticLabel: film.project.title,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AppPhoto(film.project.media),
                const _BottomShade(strong: true),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 68,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        film.project.title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '★ ${Fmt.rating(film.rating)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            TextSpan(text: ' · ${film.count} ratings'),
                          ],
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xD1FFFFFF),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '“${film.quote.text}”',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xF0FFFFFF),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Avatar(
                            quoteBy.photo,
                            size: 20,
                            initials: quoteBy.initials,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            quoteBy.name,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xC7FFFFFF),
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
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: _MyRating(stars: film.myStars, onRate: onRate),
          ),
        ],
      ),
    );
  }
}

/// The frosted pill at the foot of a film card (`.fcard-rate`,
/// `.fcard-mine`). Before rating, each star opens the review sheet with
/// that many stars chosen; after, the whole pill reopens it to edit.
class _MyRating extends StatelessWidget {
  const _MyRating({required this.stars, required this.onRate});

  final double? stars;
  final ValueChanged<int?> onRate;

  @override
  Widget build(BuildContext context) {
    final rated = stars != null;
    final pill = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: const Color(0x8C06141B),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x33FFFFFF)),
          ),
          child: rated
              ? Row(
                  children: [
                    // `.fcard .stars-fill` is white.
                    StarRating(
                      stars!,
                      size: 15,
                      color: Colors.white,
                      empty: const Color(0x66FFFFFF),
                    ),
                    const SizedBox(width: 10),
                    Text('You rated it ${Fmt.rating(stars!)}', style: _label),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Rate it', style: _label),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 1; i <= 5; i++)
                          Semantics(
                            button: true,
                            label: '$i star${i == 1 ? '' : 's'}',
                            excludeSemantics: true,
                            child: Pressable(
                              scale: 1.2,
                              onTap: () => onRate(i),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 3,
                                  vertical: 6,
                                ),
                                child: Icon(
                                  LucideIcons.star,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
    if (!rated) return pill;
    return Semantics(
      button: true,
      label: 'You rated it ${Fmt.rating(stars!)} out of 5. Edit your review',
      excludeSemantics: true,
      child: Pressable(scale: 0.98, onTap: () => onRate(null), child: pill),
    );
  }

  static const _label = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: Colors.white,
  );
}

/// Person card with a haloed round photo breaking out of the top (`.pcard`).
class PersonCard extends StatelessWidget {
  const PersonCard({required this.person, this.onTap, super.key});

  /// How far the photo ring rises above the card itself.
  static const _rise = 42.0;

  /// Rail height for a card (108, more with larger text) plus its rising
  /// photo.
  static double railHeight(BuildContext context) =>
      108 * textGrow(context) + _rise + 4;

  final Person person;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // The photo ring and save button rise 42 above the card. They sit
    // inside the Stack (the card starts 42 down) because Flutter only
    // delivers taps inside a widget's bounds.
    return Stack(
      children: [
        // Fill the rail slot; without a width the card shrinks to its
        // text and the photo ring hangs off its edge (`.pcard`, 160x108).
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: _rise),
          constraints: const BoxConstraints(minHeight: 108),
          decoration: AppDecor.card(radius: 22).copyWith(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, 0.72],
              colors: [AppColors.fillStrong, AppColors.surface],
            ),
          ),
          padding: const EdgeInsets.only(top: 44),
          child: Pressable(
            onTap: onTap,
            semanticLabel: '${person.name}, ${person.role}',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    person.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    person.role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.meta.copyWith(height: 1.3),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Center(
            // The photo opens the same profile as the card, which screen
            // readers already announce ("name, craft"): one stop, not two.
            child: ExcludeSemantics(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onTap,
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: AppColors.fillStrong,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.hairline),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: AppColors.surface, spreadRadius: 3),
                          BoxShadow(
                            color: Color(0x4D06141B),
                            offset: Offset(0, 6),
                            blurRadius: 14,
                            spreadRadius: -6,
                          ),
                        ],
                      ),
                      child: Avatar(
                        person.photo,
                        size: 80,
                        initials: person.initials,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: -2,
          right: 16,
          child: SaveButton(
            id: person.id,
            label: person.name,
            style: SaveStyle.raised,
          ),
        ),
      ],
    );
  }
}

/// "Keep exploring" footer chips (`.dh-end`).
class KeepExploring extends StatelessWidget {
  const KeepExploring({required this.onOpen, super.key});

  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    const chips = ['Events', 'Projects', 'People', 'Opportunities'];
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        36,
        AppSpace.gutter,
        0,
      ),
      padding: const EdgeInsets.only(top: 24),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Column(
        children: [
          const Text('Keep exploring', style: AppText.sectionTitle),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in chips)
                Pressable(
                  onTap: () => onOpen(c),
                  semanticLabel: c,
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(color: AppColors.line),
                    ),

                    child: Center(
                      widthFactor: 1,
                      child: Text(c, style: const TextStyle(fontSize: 15)),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BottomShade extends StatelessWidget {
  const _BottomShade({this.strong = false});

  final bool strong;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.35, 1],
          colors: [
            const Color(0x00000000),
            Color(strong ? 0xE6000000 : 0xC7000000),
          ],
        ),
      ),
    );
  }
}
