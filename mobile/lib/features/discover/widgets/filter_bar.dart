import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/tokens.dart';
import '../discover_data.dart';

/// A facet that picks one value from a list ("Any craft ▾").
class Facet {
  const Facet(this.key, this.anyLabel, this.options);

  final String key;
  final String anyLabel;

  /// value → label
  final Map<String, String> options;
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
    this.moreFilters = const [],
    super.key,
  });

  final List<Facet> facets;
  final List<Toggle> toggles;

  /// Extra toggles behind the sliders button; omitted when empty.
  final List<Toggle> moreFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(discoverFacetsProvider);
    final notifier = ref.read(discoverFacetsProvider.notifier);
    final moreOn = moreFilters.where((t) => selected.containsKey(t.key)).length;

    // Scrolls when the chips overflow; otherwise the filters button sits at
    // the right edge (`.fbar-gap`).
    return SizedBox(
      height: 36,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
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
        label: f.options[selected[f.key]] ?? f.anyLabel,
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
    if (moreFilters.isNotEmpty) ...[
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

  Future<String?> _pick(BuildContext context, Facet f, String? current) =>
      showModalBottomSheet<String>(
        context: context,
        backgroundColor: AppColors.surface,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _OptionRow(
                label: f.anyLabel,
                selected: current == null,
                onTap: () => Navigator.pop(context, ''),
              ),
              for (final e in f.options.entries)
                _OptionRow(
                  label: e.value,
                  selected: current == e.key,
                  onTap: () => Navigator.pop(context, e.key),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );

  void _more(BuildContext context, WidgetRef ref) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final selected = ref.watch(discoverFacetsProvider);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final t in moreFilters)
                SwitchListTile.adaptive(
                  title: Text(t.label, style: const TextStyle(fontSize: 17)),
                  value: selected.containsKey(t.key),
                  activeTrackColor: AppColors.action,
                  onChanged: (_) =>
                      ref.read(discoverFacetsProvider.notifier).toggle(t.key),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    ),
  );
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
      child: GestureDetector(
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
                            fontWeight: on ? FontWeight.w600 : FontWeight.w500,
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
