import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../shell/desktop.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_photo.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/section_head.dart';
import '../../../core/widgets/stars.dart';
import '../../../core/widgets/video_screen.dart';
import '../../../data/catalog.dart';
import '../../../data/models.dart';
import '../../../data/profiles.dart';
import '../../../data/sample_data.dart';
import '../../discover/discover_data.dart';
import '../profile_data.dart';
import '../../../core/widgets/key_tap.dart';

/// Full-bleed hero photo with a dark fade and the identity block at the
/// bottom (`.phero`).
/// The cover's height: the screen less 64 on a phone; on a desktop it's
/// capped, since a window is much taller than the page is wide.
double profileHeroHeight(BuildContext context) {
  final h = MediaQuery.sizeOf(context).height - 64;
  return Desktop.of(context) ? math.min(h, 440) : h;
}

class ProfileHero extends StatelessWidget {
  const ProfileHero({
    required this.media,
    required this.height,
    required this.child,
    this.alignment = const Alignment(0, -0.4),
    this.scroll = 0,
    this.identityBottom = 52,
    this.photo = true,
    this.identity = true,
    super.key,
  });

  /// The photo layer only, fixed behind the page (`identity: false`), or
  /// the name layer only, which scrolls with it (`photo: false`).
  final bool photo;
  final bool identity;

  /// `.profile-intro { bottom }`: max(52, tab-bar clearance + 20), so 120
  /// on your own profile tab and 52 elsewhere.
  final double identityBottom;

  final Media? media;
  final double height;
  final Widget child;
  final Alignment alignment;

  /// How far the page has scrolled. The photo stays exactly where it is;
  /// the sheet slides up over it, the photo dims a little as it's
  /// covered, and the name fades out under the sheet.
  final double scroll;

  @override
  Widget build(BuildContext context) {
    final t = (scroll / height).clamp(0.0, 1.0);
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photo) ...[
            const ColoredBox(color: Color(0xFF171717)),
            // Repaints only when the photo itself changes, not on scroll.
            // No photo yet: a dark backdrop, not the light photo
            // placeholder, so the white name and details stay readable.
            if (media != null)
              RepaintBoundary(child: AppPhoto(media, alignment: alignment))
            else
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF3A3A40), Color(0xFF1C1C20)],
                  ),
                ),
              ),
            if (photo)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.18, 0.45, 0.8, 1],
                    colors: [
                      Color(0x40000000),
                      Color(0x00000000),
                      Color(0x00000000),
                      Color(0xA6000000),
                      Color(0xD9000000),
                    ],
                  ),
                ),
              ),
            if (t > 0)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.35 * t),
                ),
              ),
          ],
          // The name and buttons, fading as the sheet reaches them.
          if (identity)
            Positioned(
              left: 24,
              right: 24,
              bottom: identityBottom,
              child: Opacity(
                opacity: (1 - 2.5 * t).clamp(0.0, 1.0),
                child: child,
              ),
            ),
        ],
      ),
    );
  }
}

/// A profile's head on a computer, as on a professional network: a cover
/// band, the photo overlapping it on the left, and the name, craft and
/// buttons under it in dark text on white.
class DeskProfileHeader extends StatelessWidget {
  const DeskProfileHeader({
    required this.avatar,
    required this.name,
    this.cover,
    this.coverAlignment = Alignment.center,
    this.verified = false,
    this.onSwitch,
    this.lines = const [],
    this.stats,
    this.pill,
    this.actions,
    this.topLeft,
    this.topRight = const [],
    super.key,
  });

  /// The band's photo; without one, the brand's colours.
  final Media? cover;
  final Alignment coverAlignment;

  /// The photo or logo, about 150 across, overlapping the band.
  final Widget avatar;
  final String name;
  final bool verified;
  final VoidCallback? onSwitch;

  /// The first is the craft (larger); the rest are small.
  final List<String> lines;
  final String? stats;
  final Widget? pill;
  final Widget? actions;
  final Widget? topLeft;
  final List<Widget> topRight;

  static const _band = 190.0;
  static const _avatar = 152.0;

  @override
  Widget build(BuildContext context) {
    final lines = this.lines.where((l) => l.isNotEmpty).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _band + 64,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                height: _band,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (cover != null)
                      AppPhoto(cover, alignment: coverAlignment)
                    else
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: AppColors.dark
                                ? const [Color(0xFF2B3742), Color(0xFF5A2E24)]
                                : const [Color(0xFF253745), Color(0xFFB5452F)],
                          ),
                        ),
                      ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x40000000), Color(0x14000000)],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 28,
                top: _band - _avatar * 0.62,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surface, width: 4),
                  ),
                  child: SizedBox.square(dimension: _avatar, child: avatar),
                ),
              ),
              Positioned(
                top: 14,
                left: 14,
                right: 14,
                child: Row(children: [?topLeft, const Spacer(), ...topRight]),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 6, 28, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        letterSpacing: -0.3,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  if (verified) ...[
                    const SizedBox(width: 8),
                    Semantics(
                      label: 'Verified',
                      child: Icon(
                        LucideIcons.badgeCheck,
                        size: 22,
                        color: AppColors.verified,
                      ),
                    ),
                  ],
                  if (onSwitch != null)
                    Semantics(
                      button: true,
                      label: 'Switch who you are acting as',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: TapDetector(
                          onTap: onSwitch,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(6, 6, 0, 6),
                            child: Icon(
                              LucideIcons.chevronDown,
                              size: 22,
                              color: AppColors.text2,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              for (final (i, l) in lines.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 4 : 2),
                  child: Text(
                    l,
                    style: i == 0
                        ? TextStyle(
                            fontSize: 17,
                            height: 1.35,
                            color: AppColors.text,
                          )
                        : TextStyle(
                            fontSize: 14,
                            height: 1.4,
                            color: AppColors.text2,
                          ),
                  ),
                ),
              if (stats case final s? when s.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.circleCheck,
                        size: 14,
                        color: AppColors.text2,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          s,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.text2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (pill != null) ...[const SizedBox(height: 12), pill!],
              if (actions != null) ...[const SizedBox(height: 16), actions!],
            ],
          ),
        ),
        Divider(height: 1, color: AppColors.line),
      ],
    );
  }
}

/// "Open to work" on white (the website's profile head).
class DeskAvailable extends StatelessWidget {
  const DeskAvailable(this.text, {this.onEdit, this.off = false, super.key});

  final String text;
  final VoidCallback? onEdit;
  final bool off;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: off
            ? AppColors.fill
            : AppColors.available.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: off ? AppColors.text3 : AppColors.available,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: off ? AppColors.text2 : AppColors.available,
            ),
          ),
          if (onEdit != null) ...[
            const SizedBox(width: 7),
            Icon(LucideIcons.pencil, size: 13, color: AppColors.text2),
          ],
        ],
      ),
    );
    if (onEdit == null) return box;
    return Semantics(
      button: true,
      label: 'Availability: $text. Edit',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(onTap: onEdit, child: box),
      ),
    );
  }
}

/// Name, role, place and stats over the hero photo (`.pid`).
class HeroIdentity extends StatelessWidget {
  const HeroIdentity({
    required this.name,
    required this.lines,
    this.verified = false,
    this.overline,
    this.stats,
    this.pill,
    this.actions,
    this.mark,
    this.nameSize = 34,
    this.nameWeight = FontWeight.w600,
    this.tagline,
    this.onSwitch,
    this.statsIcon = true,
    this.statsTop = 2,
    this.markGap = 14,
    this.overlineGap = 4,
    this.taglineColor = Colors.white,
    super.key,
  });

  /// Houses show their stats without the verified mark, 8 under the line.
  final bool statsIcon;
  final double statsTop;
  final double markGap;
  final double overlineGap;
  final Color taglineColor;

  final String name;

  /// First line is the role (semi-bold); the rest are small.
  final List<String> lines;

  /// A regular 15px line under the name, used by houses.
  final String? tagline;

  /// Shows a chevron after the name that opens the identity switcher.
  final VoidCallback? onSwitch;
  final bool verified;
  final String? overline;
  final String? stats;
  final Widget? pill;
  final Widget? actions;
  final Widget? mark;
  final double nameSize;
  final FontWeight nameWeight;

  @override
  Widget build(BuildContext context) {
    const soft = Color(0xDBFFFFFF);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mark != null) ...[mark!, SizedBox(height: markGap)],
        if (overline != null)
          Padding(
            padding: EdgeInsets.only(bottom: overlineGap),
            child: Text(
              overline!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xB3FFFFFF),
              ),
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: nameSize,
                  fontWeight: nameWeight,
                  height: 1.06,
                  letterSpacing: -0.34,
                  color: Colors.white,
                ),
              ),
            ),
            if (verified) ...[
              const SizedBox(width: 8),
              Semantics(
                label: 'Verified',
                child: const Icon(
                  LucideIcons.badgeCheck,
                  size: 22,
                  color: Colors.white,
                ),
              ),
            ],
            if (onSwitch != null)
              Semantics(
                button: true,
                label: 'Switch who you are acting as',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: TapDetector(
                    onTap: onSwitch,
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(6, 6, 0, 6),
                      child: Icon(
                        LucideIcons.chevronDown,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (tagline != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              tagline!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.4, color: taglineColor),
            ),
          ),
        for (final (i, l) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 6 : 2),
            child: Text(
              l,
              textAlign: TextAlign.center,
              style: i == 0
                  ? const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      color: Color(0xF5FFFFFF),
                    )
                  : const TextStyle(fontSize: 13, height: 1.5, color: soft),
            ),
          ),
        if (stats != null && stats!.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: statsTop),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (statsIcon) ...[
                  const Icon(LucideIcons.circleCheck, size: 13, color: soft),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    stats!,
                    style: const TextStyle(fontSize: 13, color: soft),
                  ),
                ),
              ],
            ),
          ),
        if (pill != null) ...[const SizedBox(height: 10), pill!],
        // `.profile-actions` sits 36 from the screen edges (12 inside).
        if (actions != null) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: actions!,
          ),
        ],
      ],
    );
  }
}

/// "Open to work from 3 Oct" over the hero (`.pid-available`).
class AvailablePill extends StatelessWidget {
  const AvailablePill(this.text, {this.onEdit, this.off = false, super.key});

  final String text;
  final VoidCallback? onEdit;

  /// Not taking work: the dot dims (`.is-off`).
  final bool off;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onEdit,
      semanticLabel: onEdit == null ? text : 'Availability: $text. Edit',
      child: _TapHeight(
        enabled: onEdit != null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0x24FFFFFF),
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: off
                      ? const Color(0x8CFFFFFF)
                      : const Color(0xFF4CC38A),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                text,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              if (onEdit != null) ...[
                const SizedBox(width: 6),
                const Icon(LucideIcons.pencil, size: 13, color: Colors.white),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Big pill on the hero: solid ink or a dark glass outline.
class HeroButton extends StatelessWidget {
  const HeroButton(
    this.label, {
    required this.onTap,
    this.solid = true,
    this.icon,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final bool solid;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: solid ? AppColors.action : const Color(0x73000000),
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: solid ? null : Border.all(color: const Color(0x47FFFFFF)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x38000000),
              offset: Offset(0, 6),
              blurRadius: 18,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: Colors.white),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Round glass button floating over a photo (`.icon-btn--float`).
class FloatBtn extends StatelessWidget {
  const FloatBtn(
    this.icon, {
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      semanticLabel: label,
      scale: 0.9,
      onTap: onTap,
      // A 48-point target around the 40-point disc.
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0x73000000),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0x47FFFFFF)),
                ),
                child: Icon(icon, size: 20, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The rounded page that slides up over the hero (`.psheet`).
class ProfilePanel extends StatelessWidget {
  const ProfilePanel({required this.children, this.bottom = 32, super.key});

  final List<Widget> children;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AppColors.line)),
        boxShadow: [
          BoxShadow(
            color: Color(0x38000000),
            offset: Offset(0, -12),
            blurRadius: 32,
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpace.gutter,
        25,
        AppSpace.gutter,
        bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// A titled section in the panel (`.section--flush`).
class PSection extends StatelessWidget {
  const PSection({
    required this.title,
    required this.child,
    this.onSeeAll,
    this.action,
    this.subtitle,
    this.top = 32,
    super.key,
  });

  final String title;
  final Widget child;
  final VoidCallback? onSeeAll;

  /// Custom trailing action ("Edit").
  final (String, VoidCallback)? action;
  final String? subtitle;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (action != null)
            Row(
              children: [
                Expanded(child: Text(title, style: AppText.sectionTitle)),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: TapDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: action!.$2,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(action!.$1, style: AppText.sectionAction),
                    ),
                  ),
                ),
              ],
            )
          else
            SectionHead(title, onSeeAll: onSeeAll, padded: false),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(subtitle!, style: AppText.meta),
            ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Showreel cover with a play button (`.reel`).
class ReelCard extends StatelessWidget {
  const ReelCard(this.reel, {super.key});

  final Reel reel;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.98,
      semanticLabel: 'Play showreel, ${reel.title}, ${reel.duration}',
      onTap: () => openVideo(
        context,
        title: reel.title,
        poster: reel.cover,
        link: reel.url,
      ),
      // `.reel .photo { aspect-ratio: 16 / 9 }`
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.l),
            boxShadow: const [
              BoxShadow(
                color: Color(0x5706141B),
                offset: Offset(0, 18),
                blurRadius: 36,
                spreadRadius: -18,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AppPhoto(reel.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(0, 0.2),
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xA6000000)],
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  padding: const EdgeInsets.only(left: 3),
                  decoration: const BoxDecoration(
                    color: Color(0xF2F3F3F5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 30,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reel.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      reel.duration,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xDBFFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Up to five portfolio stills in a bento: one wide, the rest square,
/// with "+n" on the last when there are more (`.work-bento`).
class WorkBento extends StatelessWidget {
  const WorkBento({required this.items, required this.onOpen, super.key});

  final List<WorkImage> items;
  final void Function(int index) onOpen;

  @override
  Widget build(BuildContext context) {
    const gap = 6.0;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final unit = (w - gap * 2) / 3;
        Widget tile(
          int i,
          double width,
          double height, {
          int more = 0,
        }) => Pressable(
          scale: 0.98,
          semanticLabel:
              'Portfolio image ${i + 1} of ${items.length}: ${items[i].caption}',
          onTap: () => onOpen(i),
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AppPhoto(items[i].media),
                if (more > 0)
                  ColoredBox(
                    color: const Color(0x800A0A0C),
                    child: Center(
                      child: Text(
                        '+$more',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );

        final n = items.length;
        final Widget grid;
        if (n == 1) {
          grid = tile(0, w, unit * 2 + gap);
        } else if (n == 2) {
          grid = Row(
            children: [
              tile(0, unit * 2 + gap, unit * 2 + gap),
              const SizedBox(width: gap),
              tile(1, unit, unit * 2 + gap),
            ],
          );
        } else if (n == 3) {
          grid = Row(
            children: [
              tile(0, unit * 2 + gap, unit * 2 + gap),
              const SizedBox(width: gap),
              Column(
                children: [
                  tile(1, unit, unit),
                  const SizedBox(height: gap),
                  tile(2, unit, unit),
                ],
              ),
            ],
          );
        } else {
          final shown = n > 5 ? 5 : n;
          grid = Column(
            children: [
              Row(
                children: [
                  tile(0, unit * 2 + gap, unit),
                  const SizedBox(width: gap),
                  tile(1, unit, unit),
                ],
              ),
              const SizedBox(height: gap),
              Row(
                children: [
                  for (var i = 2; i < shown; i++) ...[
                    if (i > 2) const SizedBox(width: gap),
                    tile(
                      i,
                      shown == 4 && i == 3 ? unit * 2 + gap : unit,
                      unit,
                      more: i == shown - 1 ? n - shown : 0,
                    ),
                  ],
                ],
              ),
            ],
          );
        }
        return ClipRRect(borderRadius: BorderRadius.circular(16), child: grid);
      },
    );
  }
}

/// Poster with the role and the house that verified it (`.poster-card`).
class CreditPosterCard extends StatelessWidget {
  const CreditPosterCard({
    required this.credit,
    this.onTap,
    this.width = 144,
    super.key,
  });

  final ProfileCredit credit;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = credit.project;
    return Pressable(
      onTap: onTap,
      semanticLabel:
          '${p.title}, ${p.year}, ${credit.role}${credit.orgName == null ? '' : ', ${credit.orgName}, production verified'}',
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: width * 1.5,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.s),
                border: Border.all(color: AppColors.hairline),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    offset: Offset(0, 1),
                    blurRadius: 2,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppPhoto(Sample.poster(p.id) ?? p.media),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: const Color(0x800C0C0E),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0x38FFFFFF)),
                      ),
                      // `.poster-seal` holds the verified mark (circle check).
                      child: const Icon(
                        LucideIcons.circleCheck,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(
              p.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              credit.role,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
            if (credit.orgName != null) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      credit.orgName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: AppColors.text2),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    LucideIcons.circleCheck,
                    size: 11,
                    color: AppColors.text2,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Horizontal shelf of verified credits with the "How credits work" link.
class CreditShelf extends ConsumerWidget {
  const CreditShelf({required this.personId, super.key});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final credits = ref.watch(profileCreditsProvider(personId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: TapDetector(
            onTap: () => showCreditsHelp(context),
            child: const Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: Text(
                'How credits work',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, box) {
            // `(100% + gutter - 24px) / 2.4` of the section's width.
            final w = (box.maxWidth + AppSpace.gutter - 24) / 2.4;
            // As tall as the tallest card, so wrapped titles fit.
            return MouseDrag(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.only(top: 2, bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, c) in credits.take(6).indexed) ...[
                      if (i > 0) const SizedBox(width: 12),
                      CreditPosterCard(
                        credit: c,
                        width: w,
                        onTap: () => context.push(Paths.project(c.project.id)),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

Future<void> showCreditsHelp(BuildContext context) => showAppSheet<void>(
  context,
  title: 'How credits work',
  builder: (_) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _HelpLine(
        LucideIcons.building2,
        'A production issues the credit',
        'Only the house that made the project can credit you on it.',
      ),
      _HelpLine(
        LucideIcons.userCheck,
        'You accept it',
        "Nothing appears on your profile until you say it's right.",
      ),
      _HelpLine(
        LucideIcons.badgeCheck,
        "Then it's verified",
        'A verified credit shows the house that confirmed it, on both sides.',
      ),
      _HelpLine(
        LucideIcons.lock,
        'Independent work is yours to share',
        "Roles on projects you post yourself aren't verified yet.",
      ),
    ],
  ),
);

class _HelpLine extends StatelessWidget {
  const _HelpLine(this.icon, this.title, this.body);

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailIcon(icon),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: AppColors.text2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Row with a rounded thumb: independent projects, collaborations
/// (`.rrow`).
class ThumbRow extends StatelessWidget {
  const ThumbRow({
    required this.media,
    required this.title,
    required this.lines,
    this.onTap,
    this.thumb = 72,
    super.key,
  });

  final Media? media;
  final String title;
  final List<String> lines;
  final VoidCallback? onTap;
  final double thumb;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.98,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.m),
              child: SizedBox.square(dimension: thumb, child: AppPhoto(media)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  for (final l in lines)
                    Text(
                      l,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.35,
                        color: AppColors.text2,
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

/// Bio with a "Show more" fold after four lines.
class AboutText extends StatefulWidget {
  const AboutText(this.text, {super.key});

  final String text;

  @override
  State<AboutText> createState() => _AboutTextState();
}

class _AboutTextState extends State<AboutText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 17, height: 1.55);
    return LayoutBuilder(
      builder: (context, c) {
        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 4,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: c.maxWidth);
        final long = tp.didExceedMaxLines;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: _open ? null : 4,
              overflow: _open ? null : TextOverflow.ellipsis,
            ),
            if (long)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: TapDetector(
                  onTap: () => setState(() => _open = !_open),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _open ? 'Show less' : 'Show more',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class SkillChips extends StatelessWidget {
  const SkillChips(this.skills, {super.key});

  final List<Skill> skills;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final s in skills)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Text.rich(
              TextSpan(
                text: s.label,
                children: [
                  if (s.note != null)
                    TextSpan(
                      text: '  ${s.note}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: AppColors.text2,
                      ),
                    ),
                ],
              ),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}

/// 40px round icon on the fill colour (`.pf-ico`).
class DetailIcon extends StatelessWidget {
  const DetailIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.fill,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.hairline),
      ),
      child: Icon(icon, size: 18, color: AppColors.text),
    );
  }
}

/// Icon, small label and value (`.pf-pair`).
class DetailPair extends StatelessWidget {
  const DetailPair(this.d, {super.key});

  final Detail d;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailIcon(d.icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.label,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: AppColors.text2,
                  ),
                ),
                Text(
                  d.value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Featured external work card and plain links (`.pf-links`).
class LinksBlock extends StatelessWidget {
  const LinksBlock({required this.work, required this.links, super.key});

  final List<String> work;
  final List<String> links;

  @override
  Widget build(BuildContext context) {
    void open() => showAppSheet<void>(
      context,
      title: 'External link',
      builder: (_) => Text(
        'Links open in your browser. External work is shared by the person and is not verified.',
        style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final w in work)
          Pressable(
            scale: 0.98,
            onTap: open,
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(AppRadii.m),
                border: Border.all(color: AppColors.fillStrong),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    w,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        'External work',
                        style: TextStyle(fontSize: 15, color: AppColors.text2),
                      ),
                      SizedBox(width: 4),
                      Icon(
                        LucideIcons.externalLink,
                        size: 13,
                        color: AppColors.text2,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        for (final l in links)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              onTap: open,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(LucideIcons.externalLink, size: 13),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A film review by this person, with the poster (`.rvt`).
class ProfileReviewCard extends ConsumerWidget {
  const ProfileReviewCard({
    required this.projectId,
    required this.review,
    this.width = 322,
    super.key,
  });

  final String projectId;
  final FilmReview review;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(catalogProvider).project(projectId);
    return Pressable(
      scale: 0.98,
      onTap: () => context.push(Paths.filmReviews(projectId)),
      child: Container(
        width: width,
        padding: const EdgeInsets.all(12),
        decoration: AppDecor.card(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 76,
                height: 114,
                child: AppPhoto(Sample.poster(p.id) ?? p.media),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      StarRating(review.stars, size: 12),
                      const SizedBox(width: 8),
                      Text(
                        DiscoverData.reviewAge(review, p.releaseDate),
                        style: AppText.meta,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (review.spoiler)
                    Text(
                      'Contains spoilers',
                      style: TextStyle(
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                        color: AppColors.text2,
                      ),
                    )
                  else if (review.text.isNotEmpty)
                    Text(
                      review.text,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, height: 1.45),
                    )
                  else
                    Text(
                      'Rated, no written review',
                      style: TextStyle(
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                        color: AppColors.text2,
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

/// Reviews a person has written, newest first.
List<(String, FilmReview)> reviewsBy(Catalog c, String personId) => [
  for (final e in c.world.reviews.entries)
    for (final r in e.value)
      if (r.personId == personId) (e.key, r),
]..sort((a, b) => a.$2.hoursAgo.compareTo(b.$2.hoursAgo));

/// Three-across grid of a person's posts.
class PostGrid extends StatelessWidget {
  const PostGrid({required this.posts, super.key});

  final List<Post> posts;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 12) / 3;
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final p in posts)
              Pressable(
                scale: 0.97,
                semanticLabel: p.text,
                onTap: () => context.push(Paths.post(p.id, by: p.authorId)),
                child: SizedBox(
                  width: w,
                  height: w * 1.25,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.m),
                    child: p.isText
                        ? ColoredBox(
                            color: AppColors.fill,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                p.text,
                                maxLines: 6,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              AppPhoto(p.media.first),
                              if (p.isSet || p.isVideo)
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Icon(
                                    p.isVideo
                                        ? LucideIcons.play
                                        : LucideIcons.layers,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Gives a small control (a chip) a 48-point-tall tap area without changing
/// how it looks: transparent space above and below.
class _TapHeight extends StatelessWidget {
  const _TapHeight({required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) => !enabled
      ? child
      : ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(widthFactor: 1, heightFactor: 1, child: child),
        );
}
