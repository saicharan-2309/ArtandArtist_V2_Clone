import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/web/platform.dart';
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
import 'desktop.dart';
import 'glass_tab_bar.dart';

/// Hosts the four tab branches with the floating tab bar and Create menu.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  /// Whether the signed-in app is up (links wait for it). Counted, not
  /// set: when the shell is rebuilt (after signing in, say) the new one
  /// starts before the old one is disposed, and a plain flag would be left
  /// off with the app up, so links never opened.
  static bool get ready => _shells > 0;
  static int _shells = 0;

  /// Whether it has been up at all since the app started (a website link
  /// that starts the app on a phone waits for this).
  static bool started = false;

  /// A web link opened before the app was up, opened once it is.
  static String? pendingLink;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _createOpen = false;

  @override
  void initState() {
    super.initState();
    AppShell._shells++;
    AppShell.started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final link = AppShell.pendingLink;
      AppShell.pendingLink = null;
      webSaveLink(null);
      if (link != null && mounted) context.push(link);
    });
  }

  @override
  void dispose() {
    AppShell._shells--;
    super.dispose();
  }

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

  /// Starts what was picked from the Create menu (the phone's sheet or
  /// the website's top bar).
  void _pick(CreateAction a) {
    final acting = ref.read(actingProvider);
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
  }

  @override
  Widget build(BuildContext context) {
    final viewer = ref.watch(catalogProvider).viewer;
    final acting = ref.watch(actingProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;
    // On a desktop the sidebar replaces the tab bar, and asks for Create.
    final desktop = Desktop.of(context);
    ref.listen(createRequestProvider, (_, request) {
      if (!mounted || request.action == null) return;
      _pick(request.action!);
    });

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
        // On a computer the page's cards sit on the site's canvas.
        backgroundColor: desktop ? Colors.transparent : null,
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
                    _pick(a);
                  },
                ),
              ),
            if (!desktop)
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
                      onCreate: () =>
                          setState(() => _createOpen = !_createOpen),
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
