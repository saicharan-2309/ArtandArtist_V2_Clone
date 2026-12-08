import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/tokens.dart';
import '../core/widgets/party.dart';
import '../core/widgets/app_photo.dart';
import 'tab_glyphs.dart';
import '../core/widgets/key_tap.dart';

/// The floating "glass" tab bar (`.phone[data-nav=glass] .tabbar-pill`):
/// Home · Discover · (+) · Inbox · Profile, with a lens that slides behind
/// the active tab.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    required this.index,
    required this.onSelect,
    required this.createOpen,
    required this.onCreate,
    required this.inboxUnread,
    required this.avatar,
    this.initials = '',
    this.houseInitials,
    this.houseLogo,
    super.key,
  });

  /// Active branch: 0 Home, 1 Discover, 2 Inbox, 3 Profile.
  final int index;
  final ValueChanged<int> onSelect;
  final bool createOpen;
  final VoidCallback onCreate;
  final int inboxUnread;

  /// The viewer's photo; their [initials] when they haven't added one.
  final Media? avatar;
  final String initials;

  /// While acting as a house the Profile tab shows its monogram.
  final String? houseInitials;

  /// The house's logo, when acting for a house that has one.
  final Media? houseLogo;

  static const _labels = ['Home', 'Discover', 'Inbox', 'Profile'];
  static const _padding = 4.0;
  static const _itemPad = 18.0;
  static const _itemHeight = 56.0;
  static const _createSize = 52.0;
  static const _createMargin = 6.0;
  static const _labelStyle = TextStyle(
    fontSize: 12,
    height: 1,
    fontWeight: FontWeight.w600,
  );

  /// Height the bar occupies above the bottom inset; screens pad by this.
  static const clearance = 116.0;

  static double _labelWidth(String label) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: _labelStyle.copyWith(fontFamily: AppText.family),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width < 30 ? 30 : tp.width;
  }

  @override
  Widget build(BuildContext context) {
    // Side padding per tab shrinks on narrow phones so the bar always fits
    // with a 12pt margin each side.
    final labels = _labels.map(_labelWidth).toList();
    final fixed =
        labels.fold<double>(0, (a, b) => a + b) +
        _createSize +
        _createMargin * 2 +
        _padding * 2;
    final room = MediaQuery.sizeOf(context).width - 24;
    final pad = ((room - fixed) / (labels.length * 2)).clamp(6.0, _itemPad);
    final widths = [for (final w in labels) w + pad * 2];
    double leftOf(int i) {
      var x = 0.0;
      for (var j = 0; j < i; j++) {
        x += widths[j];
        if (j == 1) x += _createSize + _createMargin * 2;
      }
      return x;
    }

    Widget item(int i, Widget icon) => _TabItem(
      label: _labels[i],
      on: i == index,
      width: widths[i],
      onTap: () => onSelect(i),
      semanticLabel: i == 2 && inboxUnread > 0
          ? 'Inbox, $inboxUnread new'
          : _labels[i],
      icon: icon,
    );

    Color ink(int i) => i == index ? AppColors.selected : AppColors.navInk2;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.dark
                ? const Color(0xB81C1C20)
                : const Color(0x94FFFFFF), // --glass-fill, white .58
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(
              color: AppColors.dark
                  ? const Color(0x1FFFFFFF)
                  : const Color(0xB3FFFFFF),
            ), // --glass-edge
          ),
          child: Padding(
            padding: const EdgeInsets.all(_padding - 1),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 260),
                  curve: const Cubic(0.22, 0.8, 0.32, 1),
                  left: leftOf(index),
                  top: 0,
                  width: widths[index],
                  height: _itemHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.dark
                          ? const Color(0x24FFFFFF)
                          : const Color(0x1A1C1814), // lens fill
                      borderRadius: BorderRadius.all(
                        Radius.circular(AppRadii.pill),
                      ),
                      border: const Border(
                        top: BorderSide(color: Color(0x8CFFFFFF), width: 0.5),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    item(
                      0,
                      TabGlyphIcon(
                        TabGlyph.home,
                        on: index == 0,
                        color: ink(0),
                      ),
                    ),
                    item(
                      1,
                      TabGlyphIcon(
                        TabGlyph.discover,
                        on: index == 1,
                        color: ink(1),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: _createMargin,
                      ),
                      child: _CreateButton(open: createOpen, onTap: onCreate),
                    ),
                    item(
                      2,
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          TabGlyphIcon(
                            TabGlyph.inbox,
                            on: index == 2,
                            color: ink(2),
                          ),
                          if (inboxUnread > 0)
                            // `.tab-dot`: 9px with a 2px white ring outside.
                            Positioned(
                              top: -3,
                              right: -5,
                              child: Container(
                                width: 13,
                                height: 13,
                                decoration: BoxDecoration(
                                  color: AppColors.accent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.dark
                                        ? AppColors.fillStrong
                                        : Colors.white,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    item(
                      3,
                      houseInitials == null
                          ? Avatar(avatar, size: 26, initials: initials)
                          : OrgMark(houseInitials!, logo: houseLogo, size: 26),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.label,
    required this.on,
    required this.width,
    required this.onTap,
    required this.semanticLabel,
    required this.icon,
  });

  final String label;
  final bool on;
  final double width;
  final VoidCallback onTap;
  final String semanticLabel;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      label: semanticLabel,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: GlassTabBar._itemHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(height: 26, child: Center(child: icon)),
                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 190),
                  style: GlassTabBar._labelStyle.copyWith(
                    fontFamily: AppText.family,
                    color: on ? AppColors.selected : AppColors.navInk2,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                  ),
                  child: Text(label, maxLines: 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateButton extends StatelessWidget {
  const _CreateButton({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      expanded: open,
      label: 'Create',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            width: GlassTabBar._createSize,
            height: GlassTabBar._createSize,
            decoration: BoxDecoration(
              color: open ? Colors.black : AppColors.accent,
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x4706141B),
                  offset: Offset(0, 6),
                  blurRadius: 16,
                ),
              ],
            ),
            child: AnimatedRotation(
              turns: open ? 0.125 : 0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: Icon(
                LucideIcons.plus,
                color: AppColors.dark && !open
                    ? AppColors.onText
                    : Colors.white,
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
