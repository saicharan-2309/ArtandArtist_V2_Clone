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
import '../core/theme/tokens.dart';
import '../core/widgets/app_photo.dart';
import '../data/catalog.dart';
import '../data/house.dart';
import '../features/discover/widgets/discover_header.dart'
    show discoverSearchFocus;
import '../features/inbox/inbox_data.dart';
import '../features/notifications/notifications_data.dart'
    show unreadNotificationsProvider;
import '../features/notifications/notifications_sheet.dart';

/// The desktop version of the web app: browser windows at least this wide
/// get a sidebar and wider pages instead of the phone layout.
const desktopWidth = 1000.0;

/// Pages are this wide on a desktop (two-pane pages get [widePage]).
const desktopPage = 760.0;
const widePage = 1120.0;

/// Whether the desktop layout is showing.
bool desktopLayout(Size screen) =>
    (kIsWeb || debugDesktop) && screen.width >= desktopWidth;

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

/// True once someone is signed in and past the set-up steps: the sidebar
/// shows only then (sign-in and set-up have their own desktop pages).
class InAppNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) {
    if (state != value) state = value;
  }
}

final inAppProvider = NotifierProvider<InAppNotifier, bool>(InAppNotifier.new);

/// Asks the tab shell to open its Create menu (from the sidebar).
class CreateRequest extends Notifier<int> {
  @override
  int build() => 0;

  void open() => state++;
}

final createRequestProvider = NotifierProvider<CreateRequest, int>(
  CreateRequest.new,
);

/// The desktop frame around every screen: sidebar on the left, the page in
/// the middle at a readable width.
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
        router.go('/discover');
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => discoverSearchFocus.requestFocus(),
        );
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

    return Desktop(
      child: Focus(
        autofocus: true,
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: onKey,
        child: ColoredBox(
          color: AppColors.bg,
          child: Row(
            children: [
              // Separate accessibility containers: a page's own blocking (a
              // dialog, say) mustn't hide the sidebar from screen readers.
              Semantics(
                container: true,
                explicitChildNodes: true,
                // Its own overlay: the sidebar sits outside the app's pages
                // (and their overlay), and its tooltips need one to show in.
                child: SizedBox(
                  width: 248,
                  child: Overlay(
                    initialEntries: [
                      OverlayEntry(
                        builder: (_) => Material(
                          type: MaterialType.transparency,
                          child: _Sidebar(router: router),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(width: 0.5, color: AppColors.line),
              Expanded(
                child: Semantics(
                  container: true,
                  explicitChildNodes: true,
                  child: ListenableBuilder(
                    listenable: router.routerDelegate,
                    builder: (context, _) {
                      final path = _path(router);
                      final wide =
                          path == '/home' ||
                          path == '/discover' ||
                          path.startsWith('/inbox') ||
                          path.startsWith('/conversation') ||
                          path.startsWith('/settings');
                      return LayoutBuilder(
                        builder: (context, box) {
                          final width = math.min(
                            box.maxWidth,
                            wide ? widePage : desktopPage,
                          );
                          return Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.symmetric(
                                  vertical: BorderSide(
                                    color: AppColors.line,
                                    width: 0.5,
                                  ),
                                ),
                              ),
                              child: SizedBox(
                                width: width,
                                child: ClipRect(
                                  child: MediaQuery(
                                    data: media.copyWith(
                                      size: Size(width, media.size.height),
                                    ),
                                    child: child,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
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

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewer = ref.watch(catalogProvider).viewer;
    final acting = ref.watch(actingProvider);
    final house = acting == 'self'
        ? null
        : ref.watch(catalogProvider).org(acting);
    final unread = ref.watch(inboxBadgeProvider);
    final alerts = ref.watch(unreadNotificationsProvider);
    return SizedBox(
      width: 248,
      child: ListenableBuilder(
        listenable: router.routerDelegate,
        builder: (context, _) {
          final path = _path(router);
          Widget item(
            IconData icon,
            String label,
            String to, {
            bool active = false,
            int badge = 0,
            String? shortcut,
          }) => _SideItem(
            shortcut: shortcut,
            icon: icon,
            label: label,
            active: active || path == to || path.startsWith('$to/'),
            badge: badge,
            onTap: () {
              if (path == to) return;
              const tabs = ['/home', '/discover', '/inbox', '/profile'];
              tabs.contains(to) ? router.go(to) : router.push(to);
            },
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 26),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/images/brand/logo.png',
                        height: 28,
                        color: AppColors.dark ? AppColors.text : null,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Art and Artist',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ],
                  ),
                ),
                item(LucideIcons.house, 'Home', '/home', shortcut: 'Alt+H'),
                item(
                  LucideIcons.compass,
                  'Discover',
                  '/discover',
                  shortcut: 'Alt+D · /',
                ),
                item(
                  LucideIcons.messageCircle,
                  'Inbox',
                  '/inbox',
                  shortcut: 'Alt+I',
                  active: path.startsWith('/conversation'),
                  badge: unread,
                ),
                _SideItem(
                  icon: LucideIcons.bell,
                  label: 'Notifications',
                  active: false,
                  badge: alerts,
                  onTap: () {
                    final context = rootNavigatorKey.currentContext;
                    if (context != null) showNotificationsSheet(context);
                  },
                ),
                item(LucideIcons.bookmark, 'Saved', Paths.saved),
                item(
                  LucideIcons.user,
                  'Profile',
                  '/profile',
                  shortcut: 'Alt+P',
                ),
                item(LucideIcons.settings, 'Settings', Paths.settings()),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    // As the phone's tab-bar create button: in dark mode
                    // `action` is a dark grey that hides the label.
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.dark
                        ? AppColors.onText
                        : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: const Text('Create'),
                  onPressed: () {
                    router.go('/home');
                    ref.read(createRequestProvider.notifier).open();
                  },
                ),
                const Spacer(),
                _SideItem(
                  leading: Avatar(
                    house?.logo ?? viewer.photo,
                    size: 32,
                    initials: house?.initials ?? viewer.initials,
                  ),
                  label: house?.name ?? viewer.name,
                  active: false,
                  onTap: () => router.go('/profile'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SideItem extends StatefulWidget {
  const _SideItem({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
    this.leading,
    this.badge = 0,
    this.shortcut,
  });

  final IconData? icon;
  final Widget? leading;
  final String label;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  /// Its keyboard shortcut ("Alt+H"), shown faintly on hover.
  final String? shortcut;

  @override
  State<_SideItem> createState() => _SideItemState();
}

class _SideItemState extends State<_SideItem> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.active;
    final shortcut = widget.shortcut;
    final row = Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Semantics(
          button: true,
          label: widget.label,
          selected: on,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: widget.onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: on
                      ? AppColors.fillStrong
                      : _hover
                      ? AppColors.fill
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    widget.leading ??
                        Icon(widget.icon, size: 21, color: AppColors.text),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    // Its keyboard shortcut, faint, while the pointer is on it.
                    if (_hover && shortcut != null && widget.badge == 0)
                      ExcludeSemantics(
                        child: Text(
                          shortcut,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.text3,
                          ),
                        ),
                      ),
                    if (widget.badge > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.danger,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          widget.badge > 99 ? '99+' : '${widget.badge}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return row;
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
