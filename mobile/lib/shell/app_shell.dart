import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/routes.dart';
import '../core/theme/tokens.dart';
import '../core/widgets/outer_shadow.dart';
import '../data/catalog.dart';
import '../core/widgets/app_sheet.dart';
import '../core/widgets/group_list.dart';
import '../core/widgets/nav_bar.dart';
import '../data/house.dart';
import '../features/create/new_project_sheet.dart';
import '../features/house/role_sheets.dart';
import '../features/inbox/inbox_data.dart';
import '../features/profile/profile_sheets.dart';
import 'create_sheet.dart';
import 'glass_tab_bar.dart';

/// Hosts the four tab branches with the floating tab bar and Create menu.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _createOpen = false;

  void _select(int i) {
    setState(() => _createOpen = false);
    // Tapping the active tab returns that branch to its first screen.
    widget.shell.goBranch(i, initialLocation: i == widget.shell.currentIndex);
  }

  /// The Create menu while acting as a house.
  void _houseCreate(CreateAction a, String orgId) {
    final c = ref.read(catalogProvider);
    final making = [
      for (final p in c.projects)
        if (p.orgIds.contains(orgId) && !p.isReleased) p,
    ];
    switch (a) {
      case CreateAction.lookingFor:
        if (making.isEmpty) {
          showToast(context, 'Start a project first, then add roles to it');
        } else if (making.length == 1) {
          showAddRoleSheet(context, project: making.first, orgId: orgId);
        } else {
          showAppSheet<void>(
            context,
            title: 'Which project?',
            builder: (sheet) => Group(
              children: [
                for (final p in making)
                  GroupRow(
                    label: p.title,
                    detail: '${p.format} · ${p.stage}',
                    onTap: () {
                      Navigator.pop(sheet);
                      showAddRoleSheet(context, project: p, orgId: orgId);
                    },
                  ),
              ],
            ),
          );
        }
      case CreateAction.project:
        showNewProjectSheet(context);
      case CreateAction.event:
        context.push(Paths.composeEvent());
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewer = ref.watch(catalogProvider).viewer;
    final acting = ref.watch(actingProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;

    // Back: closes the Create menu; on Discover, Inbox or Profile goes to
    // Home; only on Home does it leave the app.
    final onHome = widget.shell.currentIndex == 0;
    return PopScope(
      canPop: !_createOpen && onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_createOpen) {
          setState(() => _createOpen = false);
        } else if (!onHome) {
          widget.shell.goBranch(0);
        }
      },
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(child: widget.shell),
            if (_createOpen)
              Positioned.fill(
                child: CreateSheet(
                  onClose: () => setState(() => _createOpen = false),
                  houseName: acting == 'self'
                      ? null
                      : ref.read(catalogProvider).org(acting).name,
                  onPick: (a) {
                    setState(() => _createOpen = false);
                    if (acting != 'self') {
                      _houseCreate(a, acting);
                      return;
                    }
                    switch (a) {
                      case CreateAction.post:
                        context.push(Paths.composePost);
                      case CreateAction.lookingFor:
                        context.push(Paths.composeCollab('looking'));
                      case CreateAction.openToWork:
                        showAvailabilitySheet(context, fromCreate: true);
                      case CreateAction.event:
                        context.push(Paths.composeEvent());
                      case CreateAction.project:
                        showNewProjectSheet(context);
                    }
                  },
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: (bottom + 4).clamp(14, double.infinity),
              child: Center(
                child: OuterShadow(
                  shadows: AppShadows.glass,
                  radius: 32,
                  child: GlassTabBar(
                    index: widget.shell.currentIndex,
                    onSelect: _select,
                    createOpen: _createOpen,
                    onCreate: () => setState(() => _createOpen = !_createOpen),
                    inboxUnread: ref.watch(inboxBadgeProvider),
                    avatar: viewer.photo,
                    initials: viewer.initials,
                    houseInitials: acting == 'self'
                        ? null
                        : ref.watch(catalogProvider).org(acting).initials,
                    houseLogo: acting == 'self'
                        ? null
                        : ref.watch(catalogProvider).org(acting).logo,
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
