import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/form_bits.dart';
import '../../../core/widgets/pressable.dart';
import '../discover_data.dart';
import '../../../shell/desktop.dart' show MouseDrag;
import '../../../core/widgets/key_tap.dart';

/// A facet that picks one value from a list ("Any craft ▾").
class Facet {
  const Facet(
    this.key,
    this.anyLabel,
    this.options, {
    this.title = '',
    this.groups = const [],
    this.chipLabels = const {},
  });

  final String key;
  final String anyLabel;

  /// value → label
  final Map<String, String> options;

  /// Heading of the picker sheet ("Craft", "Type").
  final String title;

  /// Optional headed groups of [options] keys (crafts by family).
  final List<(String, List<String>)> groups;

  /// Shorter labels for the chip than in the picker ("Our roles").
  final Map<String, String> chipLabels;
}

/// A big on/off tile in a filter sheet (`.filter-tile`).
class FilterTile {
  const FilterTile(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;
}

/// One-of chips in a filter sheet ("Experience", "Works in"). The first
/// option means "any".
class FilterChips {
  const FilterChips(this.label, this.key, this.options);

  final String label;
  final String key;

  /// value → label
  final Map<String, String> options;
}

/// The sheet behind the sliders button: tiles, chip groups, "Clear all"
/// and a "Show N …" button counting with the draft filters.
class MoreFilters {
  const MoreFilters({
    required this.title,
    required this.showLabel,
    this.tiles = const [],
    this.chips = const [],
  });

  final String title;
  final List<FilterTile> tiles;
  final List<FilterChips> chips;

  /// "Show 4 people" for the draft facets.
  final String Function(WidgetRef ref, Map<String, String> draft) showLabel;

  Iterable<String> get keys => [
    for (final t in tiles) t.key,
    for (final c in chips) c.key,
  ];
}

/// A facet that is simply on or off ("Open to work").
class Toggle {
  const Toggle(this.key, this.label);

  final String key;
  final String label;
}

/// Row of filter chips under the search bar (`.fbar`).
class FilterBar extends ConsumerWidget {
  const FilterBar({
    this.facets = const [],
    this.toggles = const [],
    this.more,
    super.key,
  });

  final List<Facet> facets;
  final List<Toggle> toggles;

  /// The sheet behind the sliders button; omitted when null.
  final MoreFilters? more;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(discoverFacetsProvider);
    final notifier = ref.read(discoverFacetsProvider.notifier);
    final moreOn = more == null
        ? 0
        : more!.keys.where(selected.containsKey).length;

    // Scrolls when the chips overflow; otherwise the filters button sits at
    // the right edge (`.fbar-gap`).
    return SizedBox(
      height: 36,
      child: LayoutBuilder(
        builder: (context, constraints) => MouseDrag(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: constraints.maxWidth - AppSpace.gutter * 2,
              ),
              child: IntrinsicWidth(
                child: Row(
                  children: _chips(context, ref, selected, notifier, moreOn),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _chips(
    BuildContext context,
    WidgetRef ref,
    Map<String, String> selected,
    DiscoverFacets notifier,
    int moreOn,
  ) => [
    for (final f in facets) ...[
      _FilterChip(
        label:
            f.chipLabels[selected[f.key]] ??
            f.options[selected[f.key]] ??
            f.anyLabel,
        on: selected.containsKey(f.key),
        trailing: LucideIcons.chevronDown,
        semanticLabel: '${f.anyLabel}: ${f.options[selected[f.key]] ?? 'any'}',
        onTap: () async {
          final picked = await _pick(context, f, selected[f.key]);
          if (picked != null) {
            notifier.set(f.key, picked.isEmpty ? null : picked);
          }
        },
      ),
      const SizedBox(width: 8),
    ],
    for (final t in toggles) ...[
      _FilterChip(
        label: t.label,
        on: selected.containsKey(t.key),
        onTap: () => notifier.toggle(t.key),
      ),
      const SizedBox(width: 8),
    ],
    if (more != null) ...[
      const Spacer(),
      _FilterChip(
        icon: LucideIcons.slidersHorizontal,
        on: moreOn > 0,
        badge: moreOn,
        semanticLabel: 'Filters',
        onTap: () => _more(context, ref),
      ),
    ],
  ];

  Future<String?> _pick(BuildContext context, Facet f, String? current) {
    Widget option(BuildContext sheet, String key, String label) => _OptionRow(
      label: label,
      selected: current == (key.isEmpty ? null : key),
      onTap: () => Navigator.pop(sheet, key),
    );
    return showAppSheet<String>(
      context,
      title: f.title.isEmpty ? f.anyLabel : f.title,
      padding: const EdgeInsets.only(bottom: 12),
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          option(sheet, '', f.anyLabel),
          if (f.groups.isEmpty)
            for (final e in f.options.entries) option(sheet, e.key, e.value)
          else
            for (final (label, keys) in f.groups)
              if (keys.any(f.options.containsKey)) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    14,
                    AppSpace.gutter,
                    2,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text2,
                    ),
                  ),
                ),
                for (final k in keys)
                  if (f.options.containsKey(k)) option(sheet, k, f.options[k]!),
              ],
        ],
      ),
    );
  }

  void _more(BuildContext context, WidgetRef ref) => showAppSheet<void>(
    context,
    title: more!.title,
    builder: (_) => _MoreSheet(more: more!),
  );
}

class _MoreSheet extends ConsumerStatefulWidget {
  const _MoreSheet({required this.more});

  final MoreFilters more;

  @override
  ConsumerState<_MoreSheet> createState() => _MoreSheetState();
}

class _MoreSheetState extends ConsumerState<_MoreSheet> {
  late final Map<String, String> _draft = {...ref.read(discoverFacetsProvider)};

  void _set(String key, String? value) => setState(() {
    if (value == null) {
      _draft.remove(key);
    } else {
      _draft[key] = value;
    }
  });

  @override
  Widget build(BuildContext context) {
    final m = widget.more;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (m.tiles.isNotEmpty)
          LayoutBuilder(
            builder: (context, box) {
              final per = m.tiles.length == 4 ? 2 : 3;
              final w = (box.maxWidth - 10 * (per - 1)) / per;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final t in m.tiles)
                    _Tile(
                      tile: t,
                      width: w,
                      on: _draft.containsKey(t.key),
                      onTap: () =>
                          _set(t.key, _draft.containsKey(t.key) ? null : 'on'),
                    ),
                ],
              );
            },
          ),
        for (final g in m.chips) ...[
          const SizedBox(height: 18),
          Text(g.label, style: TextStyle(fontSize: 13, color: AppColors.text2)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in g.options.entries)
                PillChip(
                  label: e.value,
                  on: (_draft[g.key] ?? g.options.keys.first) == e.key,
                  onTap: () => _set(
                    g.key,
                    e.key == g.options.keys.first || _draft[g.key] == e.key
                        ? null
                        : e.key,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: () => setState(() => m.keys.forEach(_draft.remove)),
                child: const Text(
                  'Clear all',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AppButton(
                m.showLabel(ref, _draft),
                size: ButtonSize.l,
                expand: true,
                onTap: () {
                  final n = ref.read(discoverFacetsProvider.notifier);
                  for (final k in m.keys) {
                    n.set(k, _draft[k]);
                  }
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.tile,
    required this.width,
    required this.on,
    required this.onTap,
  });

  final FilterTile tile;
  final double width;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? AppColors.selected : AppColors.text;
    return Semantics(
      button: true,
      toggled: on,
      label: tile.label,
      excludeSemantics: true,
      child: Pressable(
        scale: 0.95,
        onTap: onTap,
        child: Container(
          width: width,
          height: 92,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? AppColors.actionTintStrong : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.m),
            border: Border.all(
              color: on
                  ? AppColors.selected.withValues(alpha: 0.45)
                  : AppColors.line,
              width: on ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(tile.icon, size: 24, color: color),
              Text(
                tile.label,
                maxLines: 2,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.on,
    required this.onTap,
    this.label,
    this.icon,
    this.trailing,
    this.badge = 0,
    this.semanticLabel,
  });

  final String? label;
  final IconData? icon;
  final IconData? trailing;
  final bool on;
  final int badge;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final color = on ? AppColors.selected : AppColors.text;
    return Semantics(
      button: true,
      selected: on,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                height: 36,
                width: icon != null ? 44 : null,
                padding: icon != null
                    ? null
                    : const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: on ? AppColors.actionTintStrong : AppColors.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: on
                        ? AppColors.selected.withValues(alpha: 0.45)
                        : AppColors.fillStrong,
                    width: on ? 1.5 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: icon != null
                    ? Icon(icon, size: 17, color: color)
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label!,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: on
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: color,
                            ),
                          ),
                          if (trailing != null) ...[
                            const SizedBox(width: 6),
                            Icon(trailing, size: 15, color: color),
                          ],
                        ],
                      ),
              ),
              if (badge > 0)
                Positioned(
                  top: -5,
                  right: -5,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: AppColors.action,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$badge',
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
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      title: Text(
        label,
        style: TextStyle(
          fontSize: 17,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: selected
          ? Icon(LucideIcons.check, size: 20, color: AppColors.selected)
          : null,
    );
  }
}
