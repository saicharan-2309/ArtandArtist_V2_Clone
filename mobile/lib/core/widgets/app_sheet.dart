import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shell/desktop.dart';
import '../theme/tokens.dart';
import '../../data/house.dart';
import 'house_look.dart';
import 'key_tap.dart';

/// Opens a bottom sheet in the prototype's style (`.sheet`): 32px top
/// corners, grabber, centred title and a close button. [tall] sheets fill
/// the screen below a 56px peek; others size to their content.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  bool tall = false,
  bool scrolls = true,
  EdgeInsets padding = const EdgeInsets.fromLTRB(
    AppSpace.gutter,
    0,
    AppSpace.gutter,
    16,
  ),
}) {
  // Acting for a house: the sheet takes the house look (`.dhouse-sheet`).
  final house =
      ProviderScope.containerOf(context, listen: false).read(actingProvider) !=
      'self';
  Widget content(BuildContext context) => AppSheet(
    title: title,
    tall: tall,
    scrolls: scrolls,
    padding: padding,
    child: house
        ? HouseLook(child: Builder(builder: builder))
        : builder(context),
  );
  // On a desktop a sheet from the bottom of the page would sit far from
  // the pointer, so it opens as a dialog in the middle (same contents).
  if (Desktop.of(context)) {
    return showDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierColor: const Color(0x5206141B),
      builder: (context) {
        final media = MediaQuery.of(context);
        final height = math.min(media.size.height * 0.86, 760.0);
        return Center(
          child: SizedBox(
            width: 520,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: MediaQuery(
                data: media.copyWith(
                  size: Size(520, height + AppSheet.peek),
                  padding: EdgeInsets.zero,
                  viewPadding: EdgeInsets.zero,
                ),
                child: content(context),
              ),
            ),
          ),
        );
      },
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x5206141B),
    builder: (context) => AppSheet(
      title: title,
      tall: tall,
      scrolls: scrolls,
      padding: padding,
      child: house
          ? HouseLook(child: Builder(builder: builder))
          : builder(context),
    ),
  );
}

class AppSheet extends StatelessWidget {
  const AppSheet({
    required this.title,
    required this.child,
    this.tall = false,
    this.scrolls = true,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final String title;
  final Widget child;
  final bool tall;
  final bool scrolls;
  final EdgeInsets padding;

  static const peek = 56.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The page peeks above every sheet, as in the prototype (56 below the bar).
    final maxHeight = media.size.height - media.padding.top - peek;
    final keyboard = media.viewInsets.bottom;
    final bottom = media.padding.bottom;

    final body = Padding(
      padding: padding.copyWith(bottom: padding.bottom + bottom),
      child: child,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight - keyboard),
        child: Container(
          height: tall ? maxHeight - keyboard : null,
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: [
              BoxShadow(
                color: Color(0x0F06141B),
                offset: Offset(0, -1),
                blurRadius: 3,
              ),
              BoxShadow(
                color: Color(0x2406141B),
                offset: Offset(0, -12),
                blurRadius: 40,
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Head(title),
                if (tall || scrolls)
                  Flexible(
                    fit: tall ? FlexFit.tight : FlexFit.loose,
                    child: scrolls ? SingleChildScrollView(child: body) : body,
                  )
                else
                  body,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 63,
      child: Stack(
        children: [
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.fillStrong,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          Positioned(
            top: 27,
            left: 60,
            right: 60,
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
              semanticsLabel: title,
            ),
          ),
          Positioned(
            top: 2,
            right: 8,
            child: Semantics(
              button: true,
              label: 'Close',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: TapDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).maybePop(),
                  child: SizedBox.square(
                    dimension: 44,
                    child: Icon(LucideIcons.x, size: 20, color: AppColors.text),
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

/// A tappable row in a sheet menu ("Mute", "Report", …).
class SheetAction extends StatelessWidget {
  const SheetAction({
    required this.label,
    required this.onTap,
    this.icon,
    this.danger = false,
    this.detail,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool danger;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.text;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.m),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: color),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.3,
                        color: color,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (detail != null) Text(detail!, style: AppText.meta),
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
