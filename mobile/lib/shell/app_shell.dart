import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/routes.dart';
import '../core/theme/tokens.dart';
import '../core/widgets/outer_shadow.dart';
import '../data/catalog.dart';
import '../features/create/new_project_sheet.dart';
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

  @override
  Widget build(BuildContext context) {
    final viewer = ref.watch(catalogProvider).viewer;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return PopScope(
      canPop: !_createOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _createOpen = false);
      },
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(child: widget.shell),
            if (_createOpen)
              Positioned.fill(
                child: CreateSheet(
                  onClose: () => setState(() => _createOpen = false),
                  onPick: (a) {
                    setState(() => _createOpen = false);
                    switch (a) {
                      case CreateAction.post:
                        context.push(Paths.composePost);
                      case CreateAction.lookingFor:
                        context.push(Paths.composeCollab('looking'));
                      case CreateAction.openToWork:
                        showAvailabilitySheet(context);
                      case CreateAction.event:
                        context.push(Paths.composeEvent);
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
                    avatar: viewer.photo!,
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
