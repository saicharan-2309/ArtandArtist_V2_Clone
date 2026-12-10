import '../../../core/theme/text_fit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/saved.dart';
import '../../../data/catalog.dart';
import '../../../core/router/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_photo.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/save_button.dart';
import '../../../core/widgets/snap_physics.dart';
import '../home_feed.dart';
import '../../../shell/desktop.dart' show MouseDrag;
import '../../../core/widgets/key_tap.dart';

/// Location + notifications bell (`.dh-head`).
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    required this.city,
    required this.unread,
    this.onBell,
    super.key,
  });

  final String city;
  final int unread;
  final VoidCallback? onBell;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        8,
        AppSpace.gutter - 4,
        8,
      ),
      child: Row(
        children: [
          Icon(LucideIcons.mapPin, size: 20, color: AppColors.text),
          const SizedBox(width: 8),
          Text(
            city,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          const Spacer(),
          Semantics(
            button: true,
            label: unread > 0 ? 'Notifications, $unread new' : 'Notifications',
            excludeSemantics: true,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: onBell,
                behavior: HitTestBehavior.opaque,
                child: SizedBox.square(
                  dimension: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(LucideIcons.bell, size: 21, color: AppColors.text),
                      // `.dot`: 9px at 8/9 in a 40px button, ringed 2px.
                      if (unread > 0)
                        Positioned(
                          top: 8,
                          right: 9,
                          child: Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              color: AppColors.selected,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.bg, width: 2),
                            ),
                          ),
                        ),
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
}

/// The five pastel shortcut tiles (`.dh-dtiles`): three tall, two wide.
class HomeTiles extends StatelessWidget {
  const HomeTiles({required this.onOpen, super.key});

  final ValueChanged<String> onOpen;

  static const _tiles = [
    ('roles', 'Opportunities', 'crews', Color(0xFFF7D9CB)),
    ('people', 'People', 'people', Color(0xFFE5DCFA)),
    ('projects', 'Projects', 'projects', Color(0xFFD8E3FA)),
    ('events', 'Events', 'events', Color(0xFFF5E8C4)),
    ('reviews', 'Reviews', 'reviews', Color(0xFFD3EEDF)),
  ];

  @override
  Widget build(BuildContext context) {
    Widget tile(int i, {required bool big}) {
      final (key, label, icon, tint) = _tiles[i];
      final iconWidget = Image.asset(
        Media.asset('tiles/$icon'),
        width: big ? 40 : 32,
        height: big ? 40 : 32,
      );
      // One line that shrinks to fit (large system text, narrow phones)
      // instead of being cut off ("Opportunitie").
      final text = Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            maxLines: 1,
            softWrap: false,
          ),
        ),
      );
      return Expanded(
        child: Pressable(
          scale: 0.96,
          semanticLabel: label,
          onTap: () => onOpen(key),
          child: Container(
            height: (big ? 82 : 52) * textGrow(context),
            padding: big
                ? const EdgeInsets.symmetric(horizontal: 6, vertical: 8)
                : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              // color-mix(tint 45%, surface) → tint, top to bottom
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: AppColors.dark
                    ? const [Color(0xFF2A2A2E), Color(0xFF26262A)]
                    : [Color.lerp(AppColors.surface, tint, 0.45)!, tint],
              ),
              border: Border.all(color: AppColors.hairline),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(16)),
              border: Border(
                top: BorderSide(
                  color: AppColors.dark
                      ? const Color(0x0FFFFFFF)
                      : const Color(0x8CFFFFFF),
                ),
              ),
            ),
            child: big
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [iconWidget, const SizedBox(height: 4), text],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [iconWidget, const SizedBox(width: 8), text],
                  ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        6,
        AppSpace.gutter,
        2,
      ),
      child: Column(
        children: [
          Row(
            children: [
              tile(0, big: true),
              const SizedBox(width: 8),
              tile(1, big: true),
              const SizedBox(width: 8),
              tile(2, big: true),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              tile(3, big: false),
              const SizedBox(width: 8),
              tile(4, big: false),
            ],
          ),
        ],
      ),
    );
  }
}

/// "This week" carousel of dark photo cards (`.wk`), with page dots.
class WeekCarousel extends StatefulWidget {
  const WeekCarousel({required this.cards, required this.onOpen, super.key});

  final List<WeekCard> cards;
  final ValueChanged<WeekCard> onOpen;

  @override
  State<WeekCarousel> createState() => _WeekCarouselState();
}

class _WeekCarouselState extends State<WeekCarousel> {
  static const _gap = 12.0;
  static const _trailing = 48.0; // .wk-track padding-right
  final _controller = ScrollController();
  int _page = 0;

  /// A phone's width of card; on a wide desktop column, no bigger than on
  /// a large phone (several then show side by side).
  static double _cardW(double width) =>
      (width - AppSpace.gutter - _trailing).clamp(0.0, 380.0);

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final w = _cardW(context.size!.width) + _gap;
      final p = (_controller.offset / w).round().clamp(
        0,
        widget.cards.length - 1,
      );
      if (p != _page) setState(() => _page = p);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardW = _cardW(constraints.maxWidth);
        final cardH = cardW * 4.7 / 4;
        return Column(
          children: [
            SizedBox(
              height: cardH + 6,
              child: MouseDrag(
                child: ListView.separated(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  physics: SnapPhysics(extent: cardW + _gap),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    2,
                    _trailing,
                    4,
                  ),
                  itemCount: widget.cards.length,
                  separatorBuilder: (_, _) => const SizedBox(width: _gap),
                  itemBuilder: (context, i) => SizedBox(
                    width: cardW,
                    child: _WeekCardView(
                      card: widget.cards[i],
                      onTap: () => widget.onOpen(widget.cards[i]),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            PageDots(count: widget.cards.length, active: _page),
          ],
        );
      },
    );
  }
}

class _WeekCardView extends StatelessWidget {
  const _WeekCardView({required this.card, required this.onTap});

  final WeekCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.985,
      onTap: onTap,
      semanticLabel: '${card.chip}. ${card.title}',
      child: Container(
        decoration: AppDecor.card(radius: 20, color: AppColors.cardDark),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AppPhoto(card.media),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.3, 0.48, 1],
                  colors: [
                    Color(0x38000000),
                    Color(0x00000000),
                    Color(0x1F000000),
                    Color(0xDB000000),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x66121214),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(color: const Color(0x38FFFFFF)),
                ),
                child: Text(
                  card.chip,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: SaveButton(
                id: card.id,
                label: card.title,
                style: SaveStyle.floating,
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
                    card.reason,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xD9FFFFFF),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    card.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    card.meta,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xCCFFFFFF),
                      height: 1.4,
                    ),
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

/// Dots under a carousel; the active one stretches into a dash (`.dh-dots`).
class PageDots extends StatelessWidget {
  const PageDots({required this.count, required this.active, super.key});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    // `.wk-step-bar`: 18×3 bars, the active one 32 wide and darker.
    return SizedBox(
      height: 32,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.ease,
              width: i == active ? 32 : 18,
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                color: AppColors.text.withValues(
                  alpha: i == active ? 0.8 : 0.16,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Continue where you left off": the people, roles and projects you saved,
/// oldest first, as pills under the tiles (`.dh-continue`).
class ContinueStrip extends ConsumerWidget {
  const ContinueStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final items = <(String, Widget, String)>[];
    for (final id in ref.watch(savedProvider)) {
      final person = c.people.where((p) => p.id == id).firstOrNull;
      final role = c.opportunities.where((o) => o.id == id).firstOrNull;
      final project = c.projects.where((p) => p.id == id).firstOrNull;
      if (person != null) {
        items.add((
          Paths.person(id),
          Avatar(person.photo, size: 26, initials: person.initials),
          person.name,
        ));
      } else if (role != null) {
        items.add((
          Paths.opportunity(id),
          _thumb(role.media),
          '${role.role} · ${role.project}',
        ));
      } else if (project != null) {
        items.add((Paths.project(id), _thumb(project.media), project.title));
      }
      if (items.length == 6) break;
    }
    if (items.isEmpty) return const SizedBox.shrink();

    return Semantics(
      container: true,
      label: 'Continue where you left off',
      child: SizedBox(
        height: 44,
        child: MouseDrag(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              0,
              AppSpace.gutter,
              4,
            ),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final (path, lead, label) = items[i];
              return Pressable(
                scale: 0.97,
                semanticLabel: 'Continue: $label',
                onTap: () => context.push(path),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      lead,
                      const SizedBox(width: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  static Widget _thumb(Media m) =>
      ClipOval(child: SizedBox.square(dimension: 28, child: AppPhoto(m)));
}
