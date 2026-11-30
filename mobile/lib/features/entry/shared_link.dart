import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../shell/app_shell.dart';

/// A shared link's public card (a profile, house, role or project), read
/// through the database's public_card function, for someone who opened the
/// link before signing in. Sign-in then opens the page itself.
class SharedLink {
  const SharedLink(this.kind, this.id);

  /// 'person', 'house', 'role' or 'project' (public_card's kinds).
  final String kind;
  final String id;

  static const _kinds = {
    'person': 'person',
    'org': 'house',
    'opportunity': 'role',
    'project': 'project',
  };

  /// The link the browser opened, if it's one with a public card.
  static SharedLink? get pending {
    if (!kIsWeb) return null;
    final link = AppShell.pendingLink;
    if (link == null) return null;
    final parts = Uri.parse(link).pathSegments;
    if (parts.length != 2) return null;
    final kind = _kinds[parts[0]];
    if (kind == null || !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(parts[1])) {
      return null;
    }
    return SharedLink(kind, parts[1]);
  }

  static final _cache = <String, Future<Map<String, dynamic>?>>{};

  Future<Map<String, dynamic>?> load() =>
      _cache.putIfAbsent('$kind/$id', () async {
        try {
          final card = await Supabase.instance.client.rpc(
            'public_card',
            params: {'kind': kind, 'ref': id},
          );
          return card is Map<String, dynamic> ? card : null;
        } catch (_) {
          return null;
        }
      });
}

/// "You were sent …": the shared link's card, above the sign-in.
class SharedLinkCard extends StatelessWidget {
  const SharedLinkCard(this.link, {this.compact = false, super.key});

  final SharedLink link;

  /// On a phone: one row.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: link.load(),
      builder: (context, snap) {
        final c = snap.data;
        if (c == null) return const SizedBox.shrink();
        final (title, lines, image, round, cta) = _describe(c);
        final size = compact ? 48.0 : 64.0;
        final picture = image == null
            ? Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: AppColors.fill,
                  borderRadius: BorderRadius.circular(round ? size : 10),
                ),
                child: Icon(switch (link.kind) {
                  'role' => LucideIcons.briefcase,
                  'project' => LucideIcons.clapperboard,
                  'house' => LucideIcons.building2,
                  _ => LucideIcons.user,
                }, color: AppColors.text2),
              )
            : round
            ? Avatar(Media.stored(image), size: size)
            : ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox.square(
                  dimension: size,
                  child: AppPhoto(Media.stored(image)),
                ),
              );
        // Material gives the text the app's font (and no warning
        // underline) wherever the card sits.
        return Material(
          type: MaterialType.transparency,
          child: Semantics(
            container: true,
            label: 'Shared with you: $title. $cta',
            excludeSemantics: true,
            child: Container(
              padding: EdgeInsets.all(compact ? 12 : 18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(compact ? 12 : 14),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  picture,
                  SizedBox(width: compact ? 12 : 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 15 : 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        for (final l in lines.where((l) => l.isNotEmpty))
                          Text(
                            l,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 13 : 14,
                              color: AppColors.text2,
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          cta,
                          style: TextStyle(
                            fontSize: compact ? 12.5 : 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.brand,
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
      },
    );
  }

  static (String, List<String>, String?, bool, String) _describe(
    Map<String, dynamic> c,
  ) {
    String s(String k) => (c[k] as String?)?.trim() ?? '';
    String dot(List<String> parts) =>
        parts.where((p) => p.isNotEmpty).join(' · ');
    return switch (c['kind']) {
      'person' => (
        s('name'),
        [
          dot([s('headline').isEmpty ? s('craft') : s('headline'), s('city')]),
        ],
        c['photo'] as String?,
        true,
        'Sign in or join to see their work and credits',
      ),
      'house' => (
        s('name'),
        [
          dot(['Production house', s('city')]),
        ],
        (c['logo'] ?? c['cover']) as String?,
        false,
        'Sign in or join to see their projects and roles',
      ),
      'role' => (
        s('title'),
        [
          dot([s('project'), s('city')]),
          dot([s('house').isEmpty ? s('by') : s('house'), s('dates')]),
        ],
        c['image'] as String?,
        false,
        c['open'] == true
            ? 'Sign in or join to send your interest'
            : 'This role has closed. Sign in to see similar roles',
      ),
      _ => (
        s('title'),
        [
          dot([s('format'), s('year')]),
          s('house'),
        ],
        c['poster'] as String?,
        false,
        'Sign in or join to see the cast, crew and credits',
      ),
    };
  }
}
