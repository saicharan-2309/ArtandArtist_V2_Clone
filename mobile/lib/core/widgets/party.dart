import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog.dart';
import '../theme/tokens.dart';
import 'app_photo.dart';

/// A production house's monogram, used where houses have no logo
/// (`.avatar--org`, radius 24%).
class OrgMark extends StatelessWidget {
  const OrgMark(this.initials, {this.size = 28, this.logo, super.key});

  final String initials;
  final double size;

  /// The house's logo, shown in place of its initials.
  final Media? logo;

  @override
  Widget build(BuildContext context) {
    if (logo case final l?) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: SizedBox(width: size, height: size, child: AppPhoto(l)),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.text,
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      child: Text(
        initials,
        style: TextStyle(
          fontSize: size * 0.36,
          fontWeight: FontWeight.w600,
          color: AppColors.onText,
        ),
      ),
    );
  }
}

/// Avatar for any party: a person's photo/initials or a house monogram.
class PartyAvatar extends ConsumerWidget {
  const PartyAvatar(this.id, {this.size = 40, super.key});

  final String id;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    if (c.isOrg(id)) {
      return OrgMark(c.org(id).initials, logo: c.org(id).logo, size: size);
    }
    final p = c.person(id);
    return Avatar(p.photo, size: size, initials: p.initials);
  }
}
