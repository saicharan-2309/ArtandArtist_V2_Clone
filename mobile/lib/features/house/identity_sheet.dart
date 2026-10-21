import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import 'house_routes.dart';

/// "Acting as": switch between yourself and the houses you belong to.
Future<void> showIdentitySheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'Acting as',
  builder: (_) => _Identity(outer: context),
);

/// Switches identity and tells the person, so a house never acts by
/// accident.
void switchActing(BuildContext context, WidgetRef ref, String id) {
  if (ref.read(actingProvider) == id) return;
  ref.read(actingProvider.notifier).set(id);
  final c = ref.read(catalogProvider);
  showToast(
    context,
    id == 'self' ? 'Acting as you' : 'Acting as ${c.org(id).name}',
  );
}

class _Identity extends ConsumerWidget {
  const _Identity({required this.outer});

  final BuildContext outer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final acting = ref.watch(actingProvider);
    final houses = ref.watch(membershipsProvider);
    final pending = ref.watch(pendingHousesProvider);

    Widget row({
      required Widget avatar,
      required String title,
      required String sub,
      required bool on,
      required VoidCallback onTap,
    }) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.m),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            avatar,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    sub,
                    style: TextStyle(fontSize: 15, color: AppColors.text2),
                  ),
                ],
              ),
            ),
            if (on) Icon(LucideIcons.check, size: 20, color: AppColors.text),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row(
          avatar: PartyAvatar(c.viewer.id, size: 44),
          title: c.viewer.name,
          sub: 'Your personal profile',
          on: acting == 'self',
          onTap: () {
            switchActing(outer, ref, 'self');
            Navigator.pop(context);
          },
        ),
        for (final m in houses)
          row(
            avatar: OrgMark(c.org(m.orgId).initials, size: 44),
            title: c.org(m.orgId).name,
            sub: pending.contains(m.orgId)
                ? 'Private projects · verification pending'
                : 'Roles, projects and credits',
            on: acting == m.orgId,
            onTap: () {
              switchActing(outer, ref, m.orgId);
              Navigator.pop(context);
            },
          ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () {
            Navigator.pop(context);
            outer.push(HousePaths.setup);
          },
          icon: Icon(LucideIcons.plus, size: 18, color: AppColors.text),
          label: Text(
            'Set up a production house',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
        ),
      ],
    );
  }
}

/// Shown where an action is personal while acting as a house (showing
/// interest, accepting credits): "You're acting as Northstar" + switch.
class ActingNotice extends ConsumerWidget {
  const ActingNotice({required this.what, super.key});

  /// "Interest is personal."
  final String what;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final acting = ref.watch(actingProvider);
    if (acting == 'self') return const SizedBox.shrink();
    final house = ref.watch(catalogProvider).org(acting).name;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.building2, size: 18, color: AppColors.text2),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "You're acting as $house. $what",
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                color: AppColors.text2,
              ),
            ),
          ),
          TextButton(
            onPressed: () => switchActing(context, ref, 'self'),
            child: Text(
              'Switch to you',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
