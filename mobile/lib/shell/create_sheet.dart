import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/tokens.dart';
import 'glass_tab_bar.dart';
import '../core/widgets/key_tap.dart';

/// The "Create" menu that rises above the tab bar (`.create-surface`).
class CreateSheet extends StatelessWidget {
  const CreateSheet({
    required this.onClose,
    required this.onPick,
    this.houseName,
    super.key,
  });

  final VoidCallback onClose;
  final ValueChanged<CreateAction> onPick;

  /// Set while acting as a house: the menu offers the house's actions.
  final String? houseName;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              onTap: onClose,
              child: const ColoredBox(color: Color(0x47151413)),
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: GlassTabBar.clearance - 6 + bottomInset,
          child: _Surface(onPick: onPick, houseName: houseName),
        ),
      ],
    );
  }
}

enum CreateAction {
  post('Post', LucideIcons.penLine),
  lookingFor('Looking for someone', LucideIcons.userSearch),
  openToWork('Open to work', LucideIcons.circleCheck),
  event('Event', LucideIcons.calendarDays),
  project('Start an independent project', LucideIcons.plus);

  const CreateAction(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _Surface extends StatefulWidget {
  const _Surface({required this.onPick, this.houseName});

  final ValueChanged<CreateAction> onPick;
  final String? houseName;

  @override
  State<_Surface> createState() => _SurfaceState();
}

class _SurfaceState extends State<_Surface>
    with SingleTickerProviderStateMixin {
  // Rows stagger in like `.create-rows > *` (120ms + 30ms per row).
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final house = widget.houseName;
    final actions = house == null
        ? CreateAction.values
        : const [
            CreateAction.lookingFor,
            CreateAction.project,
            CreateAction.event,
          ];
    String label(CreateAction a) => house == null
        ? a.label
        : switch (a) {
            CreateAction.lookingFor => 'Open a role for $house',
            CreateAction.project => 'New project',
            CreateAction.event => 'Event by $house',
            _ => a.label,
          };
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.xl),
        boxShadow: AppShadows.raised,
      ),
      padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              'Create',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.text2,
              ),
            ),
          ),
          for (var i = 0; i < actions.length; i++)
            _Row(
              action: actions[i],
              label: label(actions[i]),
              divider: i < actions.length - 1,
              animation: CurvedAnimation(
                parent: _c,
                curve: Interval(
                  (120 + 30 * i) / 520,
                  (380 + 30 * i) / 520,
                  curve: const Cubic(0.22, 1, 0.36, 1),
                ),
              ),
              onTap: () => widget.onPick(actions[i]),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.action,
    required this.label,
    required this.divider,
    required this.animation,
    required this.onTap,
  });

  final CreateAction action;
  final String label;
  final bool divider;
  final Animation<double> animation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.25),
          end: Offset.zero,
        ).animate(animation),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Container(
                height: 52,
                margin: const EdgeInsets.only(left: 12),
                decoration: BoxDecoration(
                  border: divider
                      ? Border(bottom: BorderSide(color: AppColors.line))
                      : null,
                ),
                child: Row(
                  children: [
                    Icon(action.icon, size: 22, color: AppColors.text),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(fontSize: 17, color: AppColors.text),
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 18,
                      color: AppColors.text2,
                    ),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
