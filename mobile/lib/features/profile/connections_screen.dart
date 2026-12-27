import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/account.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/world.dart';
import '../discover/discover_data.dart';
import '../discover/widgets/discover_tiles.dart' show FollowButton;
import '../inbox/inbox_data.dart';
import '../../core/widgets/key_tap.dart';

/// The people who follow the viewer, newest first. Read from the server
/// each time the profile or the list opens; sample mode makes some up.
final followersProvider = FutureProvider<List<String>>((ref) async {
  final world = ref.watch(worldProvider.select((w) => w.live));
  final c = ref.read(catalogProvider);
  if (!world) {
    return [
      for (final p in c.people)
        if (p.id != c.viewer.id && !p.isPrivate) p.id,
    ].take(9).toList();
  }
  final me = ref.watch(signedInPersonProvider) ?? c.viewer.id;
  final rows = await Supabase.instance.client
      .from('follows')
      .select('follower_id')
      .eq('person_id', me)
      .order('created_at', ascending: false);
  return [for (final r in rows) r['follower_id'] as String];
});

/// Followers, following and connections (both ways), for the viewer.
class Network {
  const Network(this.followers, this.following, this.connections);
  final List<String> followers;
  final List<String> following;
  final List<String> connections;
}

final networkProvider = Provider<Network>((ref) {
  final c = ref.watch(catalogProvider);
  final followers = ref.watch(followersProvider).value ?? const [];
  // People only: houses they follow aren't counted here.
  final following = [
    for (final id in ref.watch(followingProvider))
      if (!c.isOrg(id) && id != c.viewer.id) id,
  ];
  final mine = following.toSet();
  return Network(followers, following, [
    for (final id in followers)
      if (mine.contains(id)) id,
  ]);
});

enum NetworkTab { followers, following, connections }

/// "Followers", "Following" and "Connections" as tabs, opened on [tab].
class ConnectionsScreen extends ConsumerStatefulWidget {
  const ConnectionsScreen({this.tab = NetworkTab.followers, super.key});

  final NetworkTab tab;

  @override
  ConsumerState<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends ConsumerState<ConnectionsScreen> {
  @override
  void initState() {
    super.initState();
    // Someone may have followed since the profile opened.
    Future.microtask(() => ref.invalidate(followersProvider));
  }

  @override
  Widget build(BuildContext context) {
    final n = ref.watch(networkProvider);
    final loading = ref.watch(followersProvider).isLoading;
    final name = ref.watch(catalogProvider).viewer.name;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.tab.index,
      child: PageScaffold(
        title: name,
        body: Column(
          children: [
            TabBar(
              // Sized to their text so "7 Connections" is never clipped.
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.text,
              unselectedLabelColor: AppColors.text2,
              indicatorColor: AppColors.text,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: AppColors.line,
              labelStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
              unselectedLabelStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
              tabs: [
                Tab(text: '${n.followers.length} Followers'),
                Tab(text: '${n.following.length} Following'),
                Tab(text: '${n.connections.length} Connections'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _List(
                    n.followers,
                    loading: loading,
                    empty: 'No one follows you yet.',
                    follow: true,
                  ),
                  _List(n.following, empty: "You don't follow anyone yet."),
                  _List(
                    n.connections,
                    loading: loading,
                    empty:
                        'People you follow who follow you back show up here.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _List extends ConsumerWidget {
  const _List(
    this.ids, {
    required this.empty,
    this.loading = false,
    this.follow = false,
  });

  final List<String> ids;
  final String empty;
  final bool loading;

  /// Followers show Follow / Following; the others show Message.
  final bool follow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    // Asking for each one loads it; rows appear as they come in.
    final people = [
      for (final id in ids)
        if (c.person(id) case final p when c.has(WorldKind.people, id)) p,
    ];
    if (people.isEmpty) {
      return Center(
        child: loading || ids.isNotEmpty
            ? const CircularProgressIndicator.adaptive()
            : Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  empty,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: AppColors.text2),
                ),
              ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        AppSpace.gutter,
        8,
        AppSpace.gutter,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: people.length,
      itemBuilder: (_, i) => _PersonRow(people[i], follow: follow),
    );
  }
}

class _PersonRow extends ConsumerWidget {
  const _PersonRow(this.p, {required this.follow});

  final Person p;
  final bool follow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final following = ref.watch(
      followingProvider.select((s) => s.contains(p.id)),
    );
    return Pressable(
      scale: 0.985,
      onTap: () => context.push(Paths.person(p.id)),
      semanticLabel: p.name,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Avatar(p.photo, size: 52, initials: p.initials),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (p.role.isNotEmpty)
                    Text(
                      p.role,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: AppColors.text2),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (follow)
              FollowButton(
                following: following,
                name: p.name,
                onTap: () => ref.read(followingProvider.notifier).toggle(p.id),
              )
            else
              _MessageButton(p),
          ],
        ),
      ),
    );
  }
}

class _MessageButton extends ConsumerWidget {
  const _MessageButton(this.p);

  final Person p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(
      button: true,
      label: 'Message ${p.name}',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: () {
            final id = ref
                .read(conversationsProvider.notifier)
                .start(
                  p.id,
                  const ThreadContext(
                    ThreadKind.direct,
                    'Direct',
                    'Direct message',
                    refId: 'direct',
                  ),
                );
            context.push(Paths.conversation(id));
          },
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: AppColors.btnEdge),
            ),
            child: const Text(
              'Message',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}

/// Followers · Following · Connections under "Edit profile": the number on
/// top, the word under it; each opens its list.
class NetworkCounts extends ConsumerWidget {
  const NetworkCounts({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(networkProvider);
    final loaded = ref.watch(followersProvider).hasValue;
    Widget count(String label, int? value, NetworkTab tab) => Expanded(
      child: Pressable(
        onTap: () => context.push(Paths.connections(tab.name)),
        semanticLabel: '${value ?? ''} $label',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value == null ? '–' : '$value',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              Text(
                label,
                style: const TextStyle(fontSize: 13, color: Color(0xDBFFFFFF)),
              ),
            ],
          ),
        ),
      ),
    );
    return SizedBox(
      width: 300,
      child: Row(
        children: [
          count(
            'Followers',
            loaded ? n.followers.length : null,
            NetworkTab.followers,
          ),
          count('Following', n.following.length, NetworkTab.following),
          count(
            'Connections',
            loaded ? n.connections.length : null,
            NetworkTab.connections,
          ),
        ],
      ),
    );
  }
}
