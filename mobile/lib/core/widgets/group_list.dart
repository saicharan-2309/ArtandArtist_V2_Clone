import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import 'house_look.dart';

/// Rounded block of rows with hairlines between them (`.group`).
class Group extends StatelessWidget {
  const Group({
    required this.children,
    this.title,
    this.note,
    this.flat = false,
    this.outlined = false,
    super.key,
  });

  final List<Widget> children;

  /// No fill: rows sit on the page with hairlines (settings lists).
  final bool flat;

  /// On the page's colour with a hairline edge (`.dhouse-page .group`).
  final bool outlined;

  /// Small heading above the group.
  final String? title;

  /// Explanatory text below the group.
  final String? note;

  @override
  Widget build(BuildContext context) {
    // In a house sheet a filled group is outlined (`.dhouse-sheet .group`).
    final outlined = this.outlined || (!flat && HouseLook.of(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              title!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.text2,
                letterSpacing: 0.2,
              ),
            ),
          ),
        Container(
          foregroundDecoration: outlined
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    flat ? 0 : (this.outlined ? 18 : 16),
                  ),
                  border: Border.all(color: AppColors.hairline),
                )
              : null,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              flat
                  ? 0
                  : outlined
                  ? (this.outlined ? 18 : 16)
                  : AppRadii.m,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ColoredBox(
            color: flat
                ? Colors.transparent
                : outlined
                ? AppColors.surface
                : AppColors.fill,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (final (i, c) in children.indexed) ...[
                    if (i > 0)
                      Padding(
                        padding: EdgeInsets.only(left: flat ? 0 : 16),
                        child: Divider(height: 1, color: AppColors.line),
                      ),
                    c,
                  ],
                ],
              ),
            ),
          ),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(note!, style: AppText.meta),
          ),
      ],
    );
  }
}

/// One row in a [Group] (`.row`): icon, label, optional value, chevron.
class GroupRow extends StatelessWidget {
  const GroupRow({
    required this.label,
    this.onTap,
    this.icon,
    this.leading,
    this.value,
    this.detail,
    this.danger = false,
    this.selected,
    this.chevron = true,
    this.trailing,
    this.inset = 16,
    super.key,
  });

  /// Side padding; 0 for rows in a flat [Group].
  final double inset;

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? leading;

  /// Current setting shown at the right ("English").
  final String? value;

  /// Second line under the label.
  final String? detail;
  final bool danger;

  /// When non-null the row is a choice; true shows a check.
  final bool? selected;
  final bool chevron;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // Red text needs a lighter red on the dark page (4.5:1); the red of
    // filled buttons, behind white text, stays as it is.
    final color = danger
        ? (AppColors.dark ? const Color(0xFFE2635A) : AppColors.danger)
        : AppColors.text;
    final showChevron =
        chevron && selected == null && trailing == null && onTap != null;
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: inset, vertical: 10),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                if (icon != null) ...[
                  Icon(icon, size: 22, color: color),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.4,
                          color: color,
                        ),
                      ),
                      if (detail != null)
                        Text(
                          detail!,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: AppColors.text2,
                          ),
                        ),
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    value!,
                    style: TextStyle(fontSize: 15, color: AppColors.text2),
                  ),
                ],
                ?trailing,
                if (selected == true)
                  Icon(LucideIcons.check, size: 20, color: AppColors.text),
                if (showChevron) ...[
                  const SizedBox(width: 6),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: AppColors.text3,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
