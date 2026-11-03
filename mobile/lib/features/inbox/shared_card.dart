import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/world.dart';

/// Something shared from the app into a chat: the post, profile, house,
/// project, role or event itself, opening where it lives. [path] and
/// [label] come from the message ([Paths.shared]); the label stands in
/// until the thing is loaded, or if it's gone.
class SharedCard extends ConsumerWidget {
  const SharedCard({required this.path, this.label, super.key});

  final String path;
  final String? label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final [_, kind, id] = path.split('/');
    final fallback = label ?? 'Shared from Art and Artist';

    final (
      String what,
      Widget? lead,
      Widget? cover,
      String title,
      String sub,
    ) = switch (kind) {
      'post' => _post(ref, c, id, fallback),
      'person' => (
        'Profile',
        PartyAvatar(id, size: 40),
        null,
        c.person(id).name,
        c.person(id).role,
      ),
      'org' => (
        'Production house',
        PartyAvatar(id, size: 40),
        null,
        c.org(id).name,
        c.org(id).city,
      ),
      'project' => (
        'Project',
        null,
        AppPhoto(c.project(id).media),
        _or(c.project(id).title, fallback),
        [
          c.project(id).format,
          c.project(id).year,
        ].where((s) => s.isNotEmpty).join(' · '),
      ),
      'opportunity' => (
        'Role',
        null,
        AppPhoto(c.opportunity(id).media),
        _or(c.opportunity(id).role, fallback),
        [
          c.opportunity(id).project,
          c.opportunity(id).city,
        ].where((s) => s.isNotEmpty).join(' · '),
      ),
      _ => (
        'Event',
        null,
        c.event(id).hasCover ? AppPhoto(c.event(id).media) : null,
        _or(c.event(id).title, fallback),
        c.event(id).city,
      ),
    };

    return Semantics(
      button: true,
      label: 'Open shared ${what.toLowerCase()}: $title',
      child: Pressable(
        scale: 0.98,
        onTap: () => context.push(path),
        child: Container(
          width: 240,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(AppRadii.l),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (cover != null) AspectRatio(aspectRatio: 4 / 3, child: cover),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Row(
                  children: [
                    if (lead != null) ...[lead, const SizedBox(width: 10)],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(what, style: AppText.small),
                          const SizedBox(height: 2),
                          Text(
                            title,
                            maxLines: kind == 'post' ? 4 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                          if (sub.isNotEmpty)
                            Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.meta,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _or(String s, String fallback) => s.isEmpty ? fallback : s;

  static (String, Widget?, Widget?, String, String) _post(
    WidgetRef ref,
    Catalog c,
    String id,
    String fallback,
  ) {
    final p = c.posts.where((p) => p.id == id).firstOrNull;
    if (p == null) {
      // Not in this phone's pages yet: fetch it.
      ref.read(worldProvider.notifier).want(WorldKind.posts, id);
      return ('Post', null, null, fallback, '');
    }
    final author = c.person(p.authorId);
    return (
      'Post',
      p.isText ? PartyAvatar(p.authorId, size: 40) : null,
      p.isText ? null : AppPhoto(p.media.first),
      p.text.isEmpty ? author.name : p.text,
      p.text.isEmpty ? '' : author.name,
    );
  }
}
