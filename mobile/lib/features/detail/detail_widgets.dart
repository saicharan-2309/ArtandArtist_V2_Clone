import '../../core/widgets/link_text.dart';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/widgets/nav_bar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/key_tap.dart';

/// Rows of icon + primary text (+ secondary, + action), hairlines between
/// (`.info-group`).
class InfoGroup extends StatelessWidget {
  const InfoGroup({required this.rows, super.key});

  final List<InfoRow> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: AppColors.line),
          r,
        ],
      ],
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow({
    required this.icon,
    required this.primary,
    this.secondary,
    this.action,
    this.onAction,
    super.key,
  });

  final IconData icon;
  final String primary;
  final String? secondary;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Icon(icon, size: 20, color: AppColors.text2),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  primary,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                if (secondary != null)
                  Text(
                    secondary!,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.text2,
                    ),
                  ),
                if (action != null)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: TapDetector(
                      onTap: onAction,
                      behavior: HitTestBehavior.opaque,
                      // 44 tall (Apple's minimum tap size); the design's
                      // `.info-action` was 4 above and 32 tall.
                      child: Container(
                        height: 44,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              action!,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(LucideIcons.externalLink, size: 14),
                          ],
                        ),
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
}

/// White round button over photos, used for Back on detail pages.
class WhiteCircleBtn extends StatelessWidget {
  const WhiteCircleBtn(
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
      // A 48-point target around the 40-point disc (placements allow for
      // the 4 points either side).
      child: SizedBox.square(dimension: 48, child: Center(child: _disc())),
    );
  }

  Widget _disc() => Container(
    width: 40,
    height: 40,
    decoration: const BoxDecoration(
      color: Color(0xF0FFFFFF),
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: Color(0x1F06141B),
          offset: Offset(0, 1),
          blurRadius: 2,
        ),
        BoxShadow(
          color: Color(0x2406141B),
          offset: Offset(0, 4),
          blurRadius: 14,
        ),
      ],
    ),
    // Stays white over photos in both themes.
    child: Icon(icon, size: 20, color: AppColors.ink),
  );
}

/// Small dark glass label on a photo ("Crew job").
class PlateLabel extends StatelessWidget {
  const PlateLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          color: const Color(0x9E12100E),
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

/// 22px section title on detail pages (`.section-title`).
class DetailSectionTitle extends StatelessWidget {
  const DetailSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
    );
  }
}

class BodyText extends StatelessWidget {
  const BodyText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      LinkedText(text, style: const TextStyle(fontSize: 17, height: 1.45));
}

class Bullets extends StatelessWidget {
  const Bullets(this.items, {super.key});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final i in items)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(4, 10, 12, 0),
                  child: CircleAvatar(
                    radius: 2.5,
                    backgroundColor: AppColors.text,
                  ),
                ),
                Expanded(
                  child: Text(
                    i,
                    style: const TextStyle(fontSize: 17, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Floating card pinned to the bottom with a price and the main action
/// (`.booking`).
class BookingBar extends StatelessWidget {
  const BookingBar({
    required this.title,
    required this.action,
    this.subtitle,
    this.urgent = false,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool urgent;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 10, 10, 10),
        decoration: BoxDecoration(
          color: AppColors.dark
              ? const Color(0xF51C1C20)
              : const Color(0xF7F8F8FA),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.hairline),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2606141B),
              offset: Offset(0, 10),
              blurRadius: 30,
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: urgent ? FontWeight.w600 : FontWeight.w400,
                        color: urgent ? AppColors.accent : AppColors.text2,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            action,
          ],
        ),
      ),
    );
  }
}

/// Soft lilac-to-rose pill for committing actions (`.btn--signature`).
class SignatureButton extends StatelessWidget {
  const SignatureButton(
    this.label, {
    required this.onTap,
    this.height = 44,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      semanticLabel: label,
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          gradient: const LinearGradient(
            colors: [Color(0xFFE9E3F5), Color(0xFFF6E1E3)],
          ),
          border: Border.all(color: const Color(0x2406141B), width: 0.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F06141B),
              offset: Offset(0, 1),
              blurRadius: 2,
            ),
            BoxShadow(
              color: Color(0x0D06141B),
              offset: Offset(0, 2),
              blurRadius: 8,
            ),
          ],
        ),
        child: Text(
          label,
          // The gradient stays light in dark mode, so the label stays ink.
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(0xFF06141B),
          ),
        ),
      ),
    );
  }
}

/// "Art and Artist never charges to apply or audition. Report"
class TrustNote extends StatelessWidget {
  const TrustNote({required this.onReport, super.key});

  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 32),
      padding: const EdgeInsets.only(top: 20),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Text.rich(
        TextSpan(
          text: 'Art and Artist never charges to apply or audition. ',
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: TapDetector(
                  onTap: onReport,
                  child: Text(
                    'Report',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        style: TextStyle(fontSize: 13, color: AppColors.text2),
      ),
    );
  }
}

/// Wraps a detail page's scroll view and fades in a frosted bar behind the
/// floating buttons once the page scrolls past [at] (`.float-bar.is-solid`).
class ScrollSolid extends StatefulWidget {
  const ScrollSolid({required this.child, this.at = 400, super.key});

  final Widget child;
  final double at;

  @override
  State<ScrollSolid> createState() => _ScrollSolidState();
}

class _ScrollSolidState extends State<ScrollSolid> {
  bool _solid = false;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            if (n.depth == 0) {
              final s = n.metrics.pixels > widget.at;
              if (s != _solid) setState(() => _solid = s);
            }
            return false;
          },
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: _solid ? 1 : 0,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    height: top + 64,
                    decoration: BoxDecoration(
                      color: AppColors.bg.withValues(alpha: 0.9),
                      border: Border(
                        bottom: BorderSide(color: AppColors.hairline),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A page whose subject is gone: a back button and a short note (`st`).
class GoneScreen extends StatelessWidget {
  const GoneScreen(this.title, {this.body, super.key});

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.gutter),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (body != null) ...[
                const SizedBox(height: 6),
                Text(body!, textAlign: TextAlign.center, style: AppText.meta),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
