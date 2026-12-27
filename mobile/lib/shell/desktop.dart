import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/router/app_router.dart';
import '../core/router/routes.dart';
import '../core/theme/appearance.dart';
import '../core/theme/tokens.dart';
import '../core/widgets/key_tap.dart';
import '../core/widgets/app_photo.dart';
import '../core/widgets/links.dart';
import '../data/catalog.dart';
import '../data/models.dart' show Person;
import '../data/house.dart';
import '../features/discover/discover_data.dart';
import '../features/discover/widgets/discover_header.dart'
    show discoverSearchFocus;
import '../features/home/home_feed.dart';
import '../features/home/widgets/home_cards.dart' show OpportunityRow;
import '../features/house/identity_sheet.dart' show switchActing;
import '../features/inbox/inbox_data.dart';
import '../features/notifications/notifications_data.dart'
    show unreadNotificationsProvider;
import '../features/notifications/notifications_sheet.dart';
import '../features/settings/settings_screen.dart' show confirmSignOut;
import 'create_sheet.dart' show CreateAction;

/// The wide layout (the top bar and card pages instead of the phone
/// layout): browser windows, and tablets held sideways, at least this wide.
/// This is where Material's "expanded" size class starts.
const desktopWidth = 840.0;

/// A tablet's short side. A phone never gets the wide layout, even when it
/// is wide enough, since phones stay upright.
const _tabletShortSide = 600.0;

/// Everything under the top bar lines up within this width.
const contentWidth = 1128.0;

/// A page's card (a profile, a role, an event) …
const desktopPage = 760.0;

/// … and the column beside it.
const railWidth = 344.0;

/// Room between the cards, and around them.
const deskGap = 24.0;

/// Whether the desktop layout is showing.
bool desktopLayout(Size screen) =>
    screen.width >= desktopWidth &&
    (kIsWeb || debugDesktop || screen.shortestSide >= _tabletShortSide);

/// Lets tests (which don't run in a browser) see the desktop layout.
@visibleForTesting
bool debugDesktop = false;

/// Marks everything inside the desktop frame, so a screen can lay itself
/// out for it (the inbox shows the open chat beside the list, for one).
/// Inside, MediaQuery reports the page's width, not the window's.
class Desktop extends InheritedWidget {
  const Desktop({required super.child, super.key});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Desktop>() != null;

  @override
  bool updateShouldNotify(Desktop old) => false;
}

/// True once someone is signed in and past the set-up steps: the top bar
/// shows only then (sign-in and set-up have their own desktop pages).
class InAppNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) {
    if (state != value) state = value;
  }
}

final inAppProvider = NotifierProvider<InAppNotifier, bool>(InAppNotifier.new);

/// Something picked from the top bar's Create menu, for the tab shell to
/// start (it knows how, as for the phone's Create sheet).
class CreateRequest extends Notifier<({int n, CreateAction? action})> {
  @override
  ({int n, CreateAction? action}) build() => (n: 0, action: null);

  void start(CreateAction action) => state = (n: state.n + 1, action: action);
}

final createRequestProvider =
    NotifierProvider<CreateRequest, ({int n, CreateAction? action})>(
      CreateRequest.new,
    );

/// How a page sits on the desktop.
enum DeskMode {
  /// Lays out its own columns of cards (Home, Discover).
  full,

  /// One wide card (the inbox, settings).
  wide,

  /// A card with a column of suggestions beside it (everything else).
  page,
}

DeskMode deskModeFor(String path) {
  if (path == '/home' || path == '/discover') return DeskMode.full;
  if (path.startsWith('/inbox') ||
      path.startsWith('/conversation') ||
      path.startsWith('/settings')) {
    return DeskMode.wide;
  }
  return DeskMode.page;
}

/// A white card on the site's canvas, as every desktop page is built of.
class DeskCard extends StatelessWidget {
  const DeskCard({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.clip = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
        boxShadow: AppColors.dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0A101820),
                  offset: Offset(0, 1),
                  blurRadius: 2,
                ),
              ],
      ),
      child: child,
    );
    if (!clip) return box;
    return ClipRRect(borderRadius: BorderRadius.circular(12), child: box);
  }
}

/// A card's title row: the title, and an action on the right.
class DeskCardHead extends StatelessWidget {
  const DeskCardHead(
    this.title, {
    this.action,
    this.onAction,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                if (subtitle case final s?)
                  Text(
                    s,
                    style: TextStyle(fontSize: 13, color: AppColors.text2),
                  ),
              ],
            ),
          ),
          if (onAction != null) DeskLink(action ?? 'See all', onTap: onAction!),
        ],
      ),
    );
  }
}

/// A quiet text button ("See all"), underlined while pointed at.
class DeskLink extends StatefulWidget {
  const DeskLink(
    this.label, {
    required this.onTap,
    this.small = false,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final bool small;

  @override
  State<DeskLink> createState() => _DeskLinkState();
}

class _DeskLinkState extends State<DeskLink> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    return KeyTap(
      onTap: widget.onTap,
      child: Semantics(
        button: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.small ? 0 : 8,
                vertical: 4,
              ),
              child: Text(
                widget.label,
                style: TextStyle(
                  fontSize: widget.small ? 12 : 14,
                  fontWeight: widget.small ? FontWeight.w500 : FontWeight.w600,
                  color: widget.small ? AppColors.text3 : AppColors.text2,
                  decoration: _hover ? TextDecoration.underline : null,
                  decorationColor: AppColors.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The desktop frame around every screen: the top bar, and under it the
/// page as cards on the site's canvas.
class DesktopFrame extends ConsumerWidget {
  const DesktopFrame({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = MediaQuery.of(context);
    if (!desktopLayout(media.size)) return child;
    if (!ref.watch(inAppProvider)) return Desktop(child: child);
    final router = ref.watch(routerProvider);
    // Keyboard shortcuts, as on other sites: "/" or Ctrl+K searches, and
    // Alt plus a letter jumps to a section. Never while typing in a field:
    // the key then goes to the field ("/" is text there).
    KeyEventResult onKey(FocusNode _, KeyEvent e) {
      if (e is! KeyDownEvent) return KeyEventResult.ignored;
      final typing =
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>() !=
          null;
      // Esc leaves a field (the search box, say), so shortcuts work again.
      if (typing && e.logicalKey == LogicalKeyboardKey.escape) {
        FocusManager.instance.primaryFocus?.unfocus();
        return KeyEventResult.handled;
      }
      if (typing) return KeyEventResult.ignored;
      final keys = HardwareKeyboard.instance;
      final k = e.logicalKey;
      if (k == LogicalKeyboardKey.slash ||
          (k == LogicalKeyboardKey.keyK &&
              (keys.isControlPressed || keys.isMetaPressed))) {
        discoverSearchFocus.requestFocus();
        return KeyEventResult.handled;
      }
      if (keys.isAltPressed) {
        final to = {
          LogicalKeyboardKey.keyH: '/home',
          LogicalKeyboardKey.keyD: '/discover',
          LogicalKeyboardKey.keyI: '/inbox',
          LogicalKeyboardKey.keyP: '/profile',
        }[k];
        if (to != null) {
          router.go(to);
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    }

    final body = ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, _) {
        final mode = deskModeFor(_path(router));
        return LayoutBuilder(
          builder: (context, box) {
            final room = box.maxWidth - deskGap * 2;
            final full = math.min(room, contentWidth);
            final rail =
                mode == DeskMode.page && full >= desktopPage + deskGap + 300;
            final pageW = switch (mode) {
              // Home and Discover centre their own columns, so a dialog
              // over them dims the whole window under the bar.
              DeskMode.full => box.maxWidth,
              DeskMode.wide => full,
              DeskMode.page =>
                rail
                    ? math.min(desktopPage, full - deskGap - railWidth)
                    : math.min(desktopPage, room),
            };
            final pageH = mode == DeskMode.full
                ? box.maxHeight
                : box.maxHeight - deskGap * 2;
            Widget page = SizedBox(
              width: pageW,
              height: pageH,
              child: MediaQuery(
                data: media.copyWith(size: Size(pageW, pageH)),
                child: child,
              ),
            );
            if (mode != DeskMode.full) {
              page = Padding(
                padding: const EdgeInsets.symmetric(vertical: deskGap),
                child: DeskCard(clip: true, child: page),
              );
            }
            return Center(
              child: SizedBox(
                width: rail ? full : pageW + (mode == DeskMode.full ? 0 : 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Its own accessibility container: a dialog on the page
                    // mustn't hide the bar or the column from screen readers.
                    Semantics(
                      container: true,
                      explicitChildNodes: true,
                      child: page,
                    ),
                    if (rail) ...[
                      const Spacer(),
                      SizedBox(
                        width: railWidth,
                        child: Semantics(
                          container: true,
                          explicitChildNodes: true,
                          child: _Rail(router: router),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    return Desktop(
      child: Focus(
        autofocus: true,
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: onKey,
        // Its own overlay: the bar and the column sit outside the app's
        // pages (and their overlay), and their menus need one to open in.
        child: Overlay(
          initialEntries: [
            OverlayEntry(
              builder: (_) => Material(
                type: MaterialType.transparency,
                child: ColoredBox(
                  color: AppColors.canvas,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        container: true,
                        explicitChildNodes: true,
                        child: _TopBar(router: router),
                      ),
                      Expanded(child: body),
                    ],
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

/// The address of the page on top (a pushed page's own, not the tab under
/// it). A composer is a dialog over a page, so it's the page's.
String _path(GoRouter router) {
  final config = router.routerDelegate.currentConfiguration;
  final last = config.isEmpty ? null : config.last;
  final path = last is ImperativeRouteMatch
      ? last.matches.uri.path
      : config.uri.path;
  if (path.startsWith('/compose')) return _under;
  return _under = path;
}

/// The last page that wasn't a composer.
String _under = '/home';

/// The bar across the top: the name, search, the sections, the "Me" menu
/// and Create.
class _TopBar extends ConsumerStatefulWidget {
  const _TopBar({required this.router});

  final GoRouter router;

  @override
  ConsumerState<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends ConsumerState<_TopBar> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    discoverSearchFocus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    discoverSearchFocus.removeListener(_focusChanged);
    _search.dispose();
    super.dispose();
  }

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  void _go(String to) {
    const tabs = ['/home', '/discover', '/inbox', '/profile'];
    if (_path(widget.router) == to) return;
    tabs.contains(to) ? widget.router.go(to) : widget.router.push(to);
  }

  /// Typing searches Discover, which opens to show the results.
  void _query(String q) {
    ref.read(discoverQueryProvider.notifier).set(q);
    if (q.isNotEmpty && _path(widget.router) != '/discover') {
      widget.router.go('/discover');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Kept in step with the query (Discover can clear it).
    final query = ref.watch(discoverQueryProvider);
    if (query != _search.text) {
      _search.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    }
    final c = ref.watch(catalogProvider);
    final acting = ref.watch(actingProvider);
    final house = acting == 'self' ? null : c.org(acting);
    final unread = ref.watch(inboxBadgeProvider);
    final alerts = ref.watch(unreadNotificationsProvider);
    final focused = discoverSearchFocus.hasFocus;

    return Container(
      height: 60,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = math.min(box.maxWidth - deskGap * 2, contentWidth);
          final roomy = w > 1080;
          // Narrow windows and tablets: the logo alone and a shorter search,
          // so the Create button is not pushed off the bar.
          final tight = w < 880;
          return Center(
            child: SizedBox(
              width: w,
              child: ListenableBuilder(
                listenable: widget.router.routerDelegate,
                builder: (context, _) {
                  final path = _path(widget.router);
                  Widget nav(
                    IconData icon,
                    String label,
                    String to, {
                    int badge = 0,
                    bool active = false,
                    String? tip,
                  }) => _NavItem(
                    icon: icon,
                    label: label,
                    badge: badge,
                    tip: tip,
                    active: active || path == to || path.startsWith('$to/'),
                    onTap: () => _go(to),
                  );
                  return Row(
                    children: [
                      _Brand(onTap: () => _go('/home'), showName: !tight),
                      const SizedBox(width: 20),
                      // Search, wider while typing.
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: focused
                            ? (roomy ? 380 : (tight ? 220 : 280))
                            : (roomy ? 300 : (tight ? 170 : 210)),
                        height: 38,
                        padding: const EdgeInsets.only(left: 12, right: 7),
                        decoration: BoxDecoration(
                          color: focused ? AppColors.surface : AppColors.fill,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: focused
                                ? AppColors.text2
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.search,
                              size: 17,
                              color: AppColors.text2,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _search,
                                focusNode: discoverSearchFocus,
                                onChanged: _query,
                                onSubmitted: (_) => _go('/discover'),
                                textInputAction: TextInputAction.search,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppColors.text,
                                ),
                                cursorColor: AppColors.text,
                                decoration: InputDecoration(
                                  isCollapsed: true,
                                  border: InputBorder.none,
                                  hintText: roomy
                                      ? 'Search people, roles, projects'
                                      : 'Search',
                                  hintMaxLines: 1,
                                  hintStyle: TextStyle(
                                    fontSize: 14,
                                    color: AppColors.text3,
                                    overflow: TextOverflow.clip,
                                  ),
                                ),
                              ),
                            ),
                            if (query.isNotEmpty)
                              _TinyButton(
                                icon: LucideIcons.x,
                                label: 'Clear search',
                                onTap: () => _query(''),
                              )
                            else if (!focused)
                              ExcludeSemantics(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: AppColors.fillStrong,
                                    ),
                                  ),
                                  child: Text(
                                    '/',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.text3,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      nav(LucideIcons.house, 'Home', '/home', tip: 'Alt+H'),
                      nav(
                        LucideIcons.compass,
                        'Discover',
                        '/discover',
                        tip: 'Alt+D',
                      ),
                      nav(
                        LucideIcons.messageCircle,
                        'Messages',
                        '/inbox',
                        badge: unread,
                        tip: 'Alt+I',
                        active: path.startsWith('/conversation'),
                      ),
                      _NavItem(
                        icon: LucideIcons.bell,
                        label: 'Notifications',
                        badge: alerts,
                        active: false,
                        onTap: () {
                          final context = rootNavigatorKey.currentContext;
                          if (context != null) showNotificationsSheet(context);
                        },
                      ),
                      _MeMenu(
                        router: widget.router,
                        active:
                            path == '/profile' ||
                            path == Paths.saved ||
                            path == Paths.network ||
                            path.startsWith('/settings'),
                        photo: house?.logo ?? c.viewer.photo,
                        initials: house?.initials ?? c.viewer.initials,
                      ),
                      Container(
                        width: 1,
                        height: 32,
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                        color: AppColors.line,
                      ),
                      _CreateMenu(
                        houseName: house?.name,
                        router: widget.router,
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.onTap, this.showName = true});

  final VoidCallback onTap;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    return KeyTap(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: 'Art and Artist, home',
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Row(
              children: [
                Image.asset(
                  'assets/images/brand/logo.png',
                  height: 30,
                  color: AppColors.dark ? AppColors.text : null,
                ),
                if (showName) ...[
                  const SizedBox(width: 10),
                  Text(
                    'Art and Artist',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      color: AppColors.text,
                    ),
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

class _TinyButton extends StatelessWidget {
  const _TinyButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return KeyTap(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: AppColors.fillStrong,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 14, color: AppColors.text2),
            ),
          ),
        ),
      ),
    );
  }
}

/// One section in the top bar: its icon over its name, with a line under
/// it while it's open.
class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.badge = 0,
    this.tip,
    this.leading,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final int badge;

  /// Its keyboard shortcut, shown on a tooltip.
  final String? tip;

  /// In place of the icon (the "Me" photo).
  final Widget? leading;

  /// After the label (the "Me" menu's arrow).
  final Widget? trailing;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.active;
    final ink = on || _hover ? AppColors.text : AppColors.text2;
    final badge = widget.badge;
    Widget item = KeyTap(
      onTap: widget.onTap,
      child: Semantics(
        button: true,
        selected: on,
        label: badge > 0 ? '${widget.label}, $badge new' : widget.label,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            behavior: HitTestBehavior.opaque,
            child: Container(
              constraints: const BoxConstraints(minWidth: 72),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: on ? AppColors.text : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 2),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      widget.leading ?? Icon(widget.icon, size: 22, color: ink),
                      if (badge > 0)
                        Positioned(
                          top: -5,
                          left: 13,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 18),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.danger,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: AppColors.surface,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              badge > 99 ? '99+' : '$badge',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          color: ink,
                        ),
                      ),
                      ?widget.trailing,
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final tip = widget.tip;
    if (tip != null) {
      item = Tooltip(
        message: '${widget.label}  ·  $tip',
        waitDuration: const Duration(milliseconds: 600),
        child: item,
      );
    }
    return item;
  }
}

/// "Me": your profile, your network, saved things, the houses you act
/// for, settings and signing out.
class _MeMenu extends ConsumerWidget {
  const _MeMenu({
    required this.router,
    required this.active,
    required this.photo,
    required this.initials,
  });

  final GoRouter router;
  final bool active;
  final Media? photo;
  final String initials;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final acting = ref.watch(actingProvider);
    final houses = ref.watch(membershipsProvider);
    final appearance = ref.watch(appearanceProvider);
    void go(String to) {
      if (_path(router) == to) return;
      to == '/profile' ? router.go(to) : router.push(to);
    }

    Widget entry(IconData icon, String label, VoidCallback onTap) =>
        MenuItemButton(
          leadingIcon: Icon(icon, size: 18),
          onPressed: onTap,
          style: _menuItemStyle,
          child: Text(label),
        );
    return MenuAnchor(
      style: _menuStyle,
      alignmentOffset: const Offset(-210, 4),
      menuChildren: [
        // Who you are, and the way to your profile.
        SizedBox(
          width: 290,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Avatar(
                      c.viewer.photo,
                      size: 52,
                      initials: c.viewer.initials,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.viewer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          Text(
                            [
                              c.viewer.role,
                              c.viewer.city,
                            ].where((s) => s.isNotEmpty).join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.text2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DeskPillButton(
                  'View profile',
                  outlined: true,
                  onTap: () {
                    if (acting != 'self') switchActing(context, ref, 'self');
                    go('/profile');
                  },
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        if (houses.isNotEmpty) ...[
          const _MenuLabel('Acting as'),
          for (final id in ['self', for (final m in houses) m.orgId])
            MenuItemButton(
              style: _menuItemStyle,
              leadingIcon: Avatar(
                id == 'self' ? c.viewer.photo : c.org(id).logo,
                size: 22,
                initials: id == 'self' ? c.viewer.initials : c.org(id).initials,
              ),
              trailingIcon: acting == id
                  ? Icon(LucideIcons.check, size: 16, color: AppColors.text)
                  : null,
              onPressed: () {
                switchActing(context, ref, id);
                router.go('/home');
              },
              child: Text(id == 'self' ? 'You' : c.org(id).name),
            ),
          const Divider(height: 1),
        ],
        entry(LucideIcons.users, 'Your network', () => go(Paths.network)),
        entry(LucideIcons.bookmark, 'Saved', () => go(Paths.saved)),
        entry(LucideIcons.settings, 'Settings', () => go(Paths.settings())),
        entry(
          AppColors.dark ? LucideIcons.sun : LucideIcons.moon,
          AppColors.dark ? 'Light mode' : 'Dark mode',
          () => ref
              .read(appearanceProvider.notifier)
              .set(AppColors.dark ? 'Light' : 'Dark'),
        ),
        if (appearance != 'System')
          entry(
            LucideIcons.monitor,
            'Match this computer',
            () => ref.read(appearanceProvider.notifier).set('System'),
          ),
        entry(LucideIcons.lifeBuoy, 'Help', () => go(Paths.settings('help'))),
        const Divider(height: 1),
        entry(LucideIcons.logOut, 'Sign out', () {
          final context = rootNavigatorKey.currentContext;
          if (context != null) confirmSignOut(context, ref);
        }),
      ],
      builder: (context, menu, _) => _NavItem(
        icon: LucideIcons.user,
        label: 'Me',
        active: active,
        leading: Avatar(photo, size: 24, initials: initials),
        trailing: Padding(
          padding: const EdgeInsets.only(left: 2),
          child: Icon(
            LucideIcons.chevronDown,
            size: 13,
            color: AppColors.text2,
          ),
        ),
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// "Create": a post, a role, being open to work, an event or a project.
class _CreateMenu extends ConsumerWidget {
  const _CreateMenu({required this.houseName, required this.router});

  final String? houseName;
  final GoRouter router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final house = houseName;
    final actions = house == null
        ? CreateAction.values
        : const [
            CreateAction.lookingFor,
            CreateAction.project,
            CreateAction.event,
          ];
    return MenuAnchor(
      style: _menuStyle,
      alignmentOffset: const Offset(-190, 4),
      menuChildren: [
        for (final a in actions)
          CreateMenuItem(
            action: a,
            houseName: house,
            onPressed: () => startCreate(ref, router, a),
          ),
      ],
      builder: (context, menu, _) => DeskPillButton(
        'Create',
        icon: LucideIcons.plus,
        brand: true,
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// Starts [a], as picking it from the phone's Create sheet would.
void startCreate(WidgetRef ref, GoRouter router, CreateAction a) {
  // A post opens as a dialog over any page; the rest start from Home,
  // where the tab shell is.
  if (_path(router) != '/home' && a != CreateAction.post) router.go('/home');
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => ref.read(createRequestProvider.notifier).start(a),
  );
}

/// One thing to create, with a line on what it's for.
class CreateMenuItem extends StatelessWidget {
  const CreateMenuItem({
    required this.action,
    required this.onPressed,
    this.houseName,
    super.key,
  });

  final CreateAction action;
  final String? houseName;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final house = houseName;
    final label = house == null
        ? switch (action) {
            CreateAction.post => 'Post',
            CreateAction.lookingFor => 'Looking for someone',
            CreateAction.openToWork => 'Open to work',
            CreateAction.event => 'Event',
            CreateAction.project => 'Independent project',
          }
        : switch (action) {
            CreateAction.lookingFor => 'Open a role for $house',
            CreateAction.project => 'New project',
            CreateAction.event => 'Event by $house',
            _ => action.label,
          };
    final line = switch (action) {
      CreateAction.post => 'Stills, frames, a reel or news',
      CreateAction.lookingFor => 'Crew, cast or a collaborator',
      CreateAction.openToWork => 'Let productions know you are free',
      CreateAction.event => 'A screening, workshop or meet-up',
      CreateAction.project => 'Start something of your own',
    };
    return MenuItemButton(
      style: _menuItemStyle.copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(290, 56)),
      ),
      leadingIcon: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.fill,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(action.icon, size: 17, color: AppColors.text),
      ),
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
            if (house == null)
              Text(
                line,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: AppColors.text2,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

MenuStyle get _menuStyle => MenuStyle(
  backgroundColor: WidgetStatePropertyAll(AppColors.surface),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  elevation: const WidgetStatePropertyAll(10),
  shadowColor: const WidgetStatePropertyAll(Color(0x55101820)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: AppColors.line),
    ),
  ),
);

ButtonStyle get _menuItemStyle => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(290, 42)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
  foregroundColor: WidgetStatePropertyAll(AppColors.text),
  iconColor: WidgetStatePropertyAll(AppColors.text2),
  overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  backgroundColor: WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)
        ? AppColors.fill
        : Colors.transparent,
  ),
  mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
  textStyle: const WidgetStatePropertyAll(
    TextStyle(
      fontFamily: AppText.family,
      fontSize: 14,
      fontWeight: FontWeight.w500,
    ),
  ),
);

class _MenuLabel extends StatelessWidget {
  const _MenuLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        color: AppColors.text3,
      ),
    ),
  );
}

/// The website's pill button: filled in ink (or the brand's rust), or
/// outlined.
class DeskPillButton extends StatefulWidget {
  const DeskPillButton(
    this.label, {
    required this.onTap,
    this.icon,
    this.outlined = false,
    this.brand = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool outlined;
  final bool brand;
  final VoidCallback onTap;

  @override
  State<DeskPillButton> createState() => _DeskPillButtonState();
}

class _DeskPillButtonState extends State<DeskPillButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final outlined = widget.outlined;
    final fill = widget.brand
        ? AppColors.brand
        : AppColors.dark
        ? AppColors.text
        : AppColors.action;
    final ink = outlined
        ? AppColors.text
        : widget.brand
        ? Colors.white
        : AppColors.onText;
    return KeyTap(
      onTap: widget.onTap,
      child: Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: outlined
                    ? (_hover ? AppColors.fill : Colors.transparent)
                    : _hover
                    ? Color.lerp(fill, Colors.black, 0.12)
                    : fill,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: outlined
                    ? Border.all(color: AppColors.text, width: 1.2)
                    : null,
              ),
              // As wide as its label (stretched, the label stays centred).
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.icon case final icon?) ...[
                    Icon(icon, size: 17, color: ink),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The column beside a page's card: people to know, roles, and the site's
/// small print.
class _Rail extends ConsumerWidget {
  const _Rail({required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final acting = ref.watch(actingProvider);
    final feed = ref.watch(homeFeedProvider);
    final c = ref.watch(catalogProvider);
    void discover(DiscoverView v) {
      ref.read(discoverViewProvider.notifier).set(v);
      router.go('/discover');
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: deskGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (acting == 'self' && feed.peopleNear.isNotEmpty) ...[
            DeskCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DeskCardHead(
                    'People near you',
                    onAction: () => discover(DiscoverView.people),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Column(
                      children: [
                        for (final p in feed.peopleNear.take(4))
                          DeskPersonRow(person: p),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (feed.opportunities.isNotEmpty) ...[
            DeskCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DeskCardHead(
                    'Roles for you',
                    onAction: () => discover(DiscoverView.opportunities),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Column(
                      children: [
                        for (final o in feed.opportunities.take(3)) ...[
                          OpportunityRow(
                            opportunity: o,
                            wrapRole: true,
                            owner: c.ownerName(o.orgId ?? o.authorId!),
                            onTap: () => router.push(Paths.opportunity(o.id)),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          SiteFooter(router: router),
        ],
      ),
    );
  }
}

/// A person in a narrow side card: photo, name, craft and town, and a
/// small Follow.
class DeskPersonRow extends ConsumerWidget {
  const DeskPersonRow({required this.person, super.key});

  final Person person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = person;
    final following = ref.watch(
      followingProvider.select((s) => s.contains(p.id)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: KeyTap(
              onTap: () => GoRouter.of(context).push(Paths.person(p.id)),
              child: Semantics(
                button: true,
                label: p.name,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => GoRouter.of(context).push(Paths.person(p.id)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Avatar(p.photo, size: 44, initials: p.initials),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                              Text(
                                [
                                  p.role,
                                  p.city,
                                ].where((s) => s.isNotEmpty).join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.3,
                                  color: AppColors.text2,
                                ),
                              ),
                              if (p.isAvailable)
                                Text(
                                  'Open to work',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.available,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (p.id != ref.watch(catalogProvider).viewer.id)
            _SmallFollow(
              following: following,
              name: p.name,
              onTap: () => ref.read(followingProvider.notifier).toggle(p.id),
            ),
        ],
      ),
    );
  }
}

class _SmallFollow extends StatefulWidget {
  const _SmallFollow({
    required this.following,
    required this.name,
    required this.onTap,
  });

  final bool following;
  final String name;
  final VoidCallback onTap;

  @override
  State<_SmallFollow> createState() => _SmallFollowState();
}

class _SmallFollowState extends State<_SmallFollow> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.following;
    return KeyTap(
      onTap: widget.onTap,
      child: Semantics(
        button: true,
        label: on ? 'Following ${widget.name}' : 'Follow ${widget.name}',
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _hover ? AppColors.fill : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(
                  color: on ? AppColors.fillStrong : AppColors.text2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    on ? LucideIcons.check : LucideIcons.plus,
                    size: 14,
                    color: on ? AppColors.text2 : AppColors.text,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    on ? 'Following' : 'Follow',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: on ? AppColors.text2 : AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The site's small print under the side columns.
class SiteFooter extends StatelessWidget {
  const SiteFooter({required this.router, super.key});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    Widget link(String label, VoidCallback onTap) =>
        DeskLink(label, small: true, onTap: onTap);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            children: [
              link('About', () => router.push(Paths.settings('about'))),
              link('Help', () => router.push(Paths.settings('help'))),
              link('Privacy', () => openLink(context, Paths.web('/privacy'))),
              link('Terms', () => openLink(context, Paths.web('/terms'))),
              link(
                'Guidelines',
                () => openLink(context, Paths.web('/guidelines')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                'assets/images/brand/logo.png',
                height: 14,
                color: AppColors.dark ? AppColors.text2 : null,
              ),
              const SizedBox(width: 6),
              Text(
                'Art and Artist © ${DateTime.now().year}',
                style: TextStyle(fontSize: 12, color: AppColors.text3),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Marks what the sign-in gate shows: the signed-in app ([inApp] true) or
/// the sign-in and set-up pages. The sidebar shows from the first until
/// the second (pages opened over the app keep it).
class InAppMarker extends ConsumerStatefulWidget {
  const InAppMarker({required this.child, this.inApp = true, super.key});

  final Widget child;

  /// False around the sign-in, sign-up and set-up pages.
  final bool inApp;

  @override
  ConsumerState<InAppMarker> createState() => _InAppMarkerState();
}

class _InAppMarkerState extends ConsumerState<InAppMarker> {
  late final InAppNotifier _inApp = ref.read(inAppProvider.notifier);

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _inApp.set(widget.inApp));
  }

  @override
  void didUpdateWidget(InAppMarker old) {
    super.didUpdateWidget(old);
    if (old.inApp != widget.inApp) {
      Future.microtask(() => _inApp.set(widget.inApp));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// How many columns a list gets on a desktop page: as many as fit at
/// [minWidth] each (one on a phone).
int desktopColumns(BuildContext context, {double minWidth = 340}) {
  if (!Desktop.of(context)) return 1;
  final inner = MediaQuery.sizeOf(context).width - AppSpace.gutter * 2;
  return math.max(1, (inner / minWidth).floor());
}

/// [children] in rows of [columns], each the same width; with
/// [divided], a hairline between rows (as the phone's lists have).
class ColumnRows extends StatelessWidget {
  const ColumnRows({
    required this.columns,
    required this.children,
    this.gap = 24,
    this.runGap = 0,
    this.divided = false,
    super.key,
  });

  final int columns;
  final List<Widget> children;
  final double gap;
  final double runGap;
  final bool divided;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (var i = 0; i < children.length; i += columns)
        children.skip(i).take(columns).toList(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0 && divided)
            Divider(height: 1, thickness: 1, color: AppColors.line),
          if (i > 0 && runGap > 0) SizedBox(height: runGap),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var k = 0; k < columns; k++) ...[
                if (k > 0) SizedBox(width: gap),
                Expanded(child: k < row.length ? row[k] : const SizedBox()),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// Lets a mouse drag sideways rails on the web (Flutter only drags with
/// touch by default, and a mouse wheel scrolls up and down).
class MouseDrag extends StatelessWidget {
  const MouseDrag({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return child;
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
      child: child,
    );
  }
}

/// Names the browser tab after the page ("Inbox · Art and Artist", a
/// person's name on their profile), so tabs and history are easy to tell
/// apart. Web only; phones have no tabs.
class WebTabTitle extends ConsumerStatefulWidget {
  const WebTabTitle({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<WebTabTitle> createState() => _WebTabTitleState();
}

class _WebTabTitleState extends ConsumerState<WebTabTitle> {
  String? _shown;

  static const _settings = {
    'account': 'Account',
    'notifications': 'Notifications',
    'privacy': 'Privacy and safety',
    'appearance': 'Appearance',
    'help': 'Help and support',
    'about': 'About',
    'blocked': 'Blocked accounts',
    'data': 'Your data',
    'delete': 'Delete account',
    'houses': 'Houses you act for',
  };

  String _title(String path) {
    if (!ref.read(inAppProvider)) return '';
    final c = ref.read(catalogProvider);
    final parts = Uri.parse(path).pathSegments;
    final id = parts.length > 1 ? parts[1] : '';
    return switch (parts.firstOrNull) {
      'home' => 'Home',
      'discover' => 'Discover',
      'inbox' => 'Inbox',
      'conversation' => 'Messages',
      'profile' => c.viewer.name,
      'person' => c.person(id).name,
      'org' => c.org(id).name,
      'project' || 'film' || 'my-project' => c.project(id).title,
      'event' => c.event(id).title,
      'opportunity' => c.opportunity(id).role,
      'post' => 'Post',
      'saved' => 'Saved',
      'network' => 'Your network',
      'connections' => 'Connections',
      'edit-profile' => 'Edit profile',
      'settings' => _settings[id] ?? 'Settings',
      'compose' => switch (id) {
        'post' => 'New post',
        'event' => 'New event',
        _ => 'New role',
      },
      'house' =>
        id == 'setup' ? 'Set up a production house' : 'Production house',
      _ => '',
    };
  }

  void _update() {
    String title;
    try {
      final config = ref
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration;
      final last = config.isEmpty ? null : config.last;
      final path = last is ImperativeRouteMatch
          ? last.matches.uri.path
          : config.uri.path;
      final page = _title(path);
      title = page.isEmpty ? 'Art and Artist' : '$page · Art and Artist';
    } catch (_) {
      title = 'Art and Artist';
    }
    if (title == _shown) return;
    _shown = title;
    SystemChrome.setApplicationSwitcherDescription(
      ApplicationSwitcherDescription(label: title, primaryColor: 0xFF06141B),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return widget.child;
    final router = ref.watch(routerProvider);
    ref.watch(inAppProvider);
    return ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, child) {
        // After the app's own title, which names the site only.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _update();
        });
        return child!;
      },
      child: widget.child,
    );
  }
}
