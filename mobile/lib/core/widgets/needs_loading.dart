import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog.dart';
import '../../data/world.dart';
import '../theme/tokens.dart';
import 'nav_bar.dart';

/// Shows [child] once [id] is loaded. Signed in, the app holds a page of
/// everything; a profile, project, role, event or post opened from a link,
/// a chat or a notification may not be in it yet, so it's fetched first.
class NeedsLoading extends ConsumerWidget {
  const NeedsLoading(this.kind, this.id, {required this.child, super.key});

  final WorldKind kind;
  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final world = ref.watch(worldProvider);
    if (!world.live || ref.watch(catalogProvider).has(kind, id)) return child;
    final loader = ref.read(worldProvider.notifier);
    // A post deleted here: its list shows what's left (or says so).
    if (kind == WorldKind.posts && loader.wasDeleted(id)) return child;
    if (loader.isMissing(kind, id)) {
      return PageScaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: Text(
              switch (kind) {
                WorldKind.people ||
                WorldKind.houses => "This profile isn't available.",
                _ => 'This is no longer available.',
              },
              textAlign: TextAlign.center,
              style: AppText.sectionTitle,
            ),
          ),
        ),
      );
    }
    loader.want(kind, id);
    return const PageScaffold(
      body: Center(child: CircularProgressIndicator.adaptive()),
    );
  }
}
