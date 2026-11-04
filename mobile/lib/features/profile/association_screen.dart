import '../../data/sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/stars.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/profiles.dart';
import '../detail/detail_widgets.dart';
import '../house/identity_sheet.dart';
import 'profile_data.dart';
import 'profile_sheets.dart';

/// Corrections asked on pending credits, and amendments asked on accepted
/// ones, by credit id → reason. The production answers; until then the
/// credit stays as it was.
class CreditAsks extends Notifier<Map<String, String>> {
  CreditAsks(this.kind);

  /// 'correction' or 'amendment'.
  final String kind;

  @override
  Map<String, String> build() => const {};
  void ask(String creditId, String reason) {
    state = {...state, creditId: reason};
    ref.read(dbSyncProvider).askCreditChange(creditId, kind, reason);
  }
}

final creditCorrectionsProvider =
    NotifierProvider<CreditAsks, Map<String, String>>(
      () => CreditAsks('correction'),
    );
final creditAmendmentsProvider =
    NotifierProvider<CreditAsks, Map<String, String>>(
      () => CreditAsks('amendment'),
    );

/// Accepts a pending credit: it moves to the profile.
void acceptCredit(BuildContext context, WidgetRef ref, PendingCredit p) {
  ref.read(acceptedCreditsProvider.notifier).add(p);
  ref.read(pendingCreditsProvider.notifier).resolve(p.id);
  ref.read(dbSyncProvider).acceptCredit(p.id);
  showToast(context, 'Credit accepted. It now shows on your profile.');
}

/// One project the viewer was added to, and where its credit stands
/// (`association`).
class AssociationScreen extends ConsumerWidget {
  const AssociationScreen(this.creditId, {super.key});

  final String creditId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final pending = ref
        .watch(pendingCreditsProvider)
        .where((p) => p.id == creditId)
        .firstOrNull;
    final accepted = ref
        .watch(acceptedCreditsProvider)
        .where((p) => p.id == creditId)
        .firstOrNull;
    final credit = pending ?? accepted;
    if (credit == null) {
      return PageScaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.lock, size: 24, color: AppColors.text2),
                const SizedBox(height: 12),
                const Text(
                  "This isn't available",
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  "It's private to the person and the production.",
                  style: AppText.meta,
                ),
              ],
            ),
          ),
        ),
      );
    }
    final project = c.project(credit.projectId);
    final house = c.org(credit.orgId);
    final correction = ref.watch(creditCorrectionsProvider)[creditId];
    final amendment = ref.watch(creditAmendmentsProvider)[creditId];
    final public = accepted != null && project.shared;
    final acting = ref.watch(actingProvider);
    final status = accepted != null
        ? amendment != null
              ? 'Accepted · amendment asked'
              : 'Accepted'
        : correction != null
        ? 'Correction sent'
        : 'Waiting for you';

    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          8,
          AppSpace.gutter,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Row(
            children: [
              Icon(
                public ? LucideIcons.globe : LucideIcons.lock,
                size: 12,
                color: AppColors.text2,
              ),
              const SizedBox(width: 6),
              Text(
                public
                    ? 'Your credit is public'
                    : 'Private to you and ${house.name}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            project.title,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text('${project.format} · ${project.stage}', style: AppText.meta),
          const SizedBox(height: 18),
          Pressable(
            scale: 0.99,
            onTap: () => context.push(Paths.org(house.id)),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: AppDecor.card(),
              child: Row(
                children: [
                  OrgMark(house.initials, logo: house.logo, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${house.name} added you as', style: AppText.meta),
                        Text(
                          credit.workingRole,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          const DetailSectionTitle('Where this stands'),
          Group(
            children: [
              const GroupRow(
                label: 'On the project',
                value: 'Added',
                chevron: false,
              ),
              GroupRow(label: 'Credit', value: status, chevron: false),
              GroupRow(
                label: 'Public',
                value: public ? project.title : 'No',
                chevron: public,
                onTap: public
                    ? () => context.push(Paths.project(project.id))
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "Being added isn't a credit. A credit is issued by ${house.name}, and shows publicly only once you accept it and the project is shared.",
            style: AppText.meta,
          ),
          if (pending != null && correction == null) ...[
            const SizedBox(height: 28),
            const DetailSectionTitle('Waiting for you'),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: AppDecor.card(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: house.name,
                      children: const [
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 3),
                            child: VerifiedBadge(size: 12),
                          ),
                        ),
                        TextSpan(text: 'credited you as'),
                      ],
                    ),
                    style: AppText.meta,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pending.role,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (acting != 'self')
                    AppButton(
                      'Switch to you to respond',
                      size: ButtonSize.s,
                      variant: ButtonVariant.plain,
                      onTap: () => switchActing(context, ref, 'self'),
                    )
                  else
                    Row(
                      children: [
                        SignatureButton(
                          'Accept',
                          height: 34,
                          onTap: () => acceptCredit(context, ref, pending),
                        ),
                        const SizedBox(width: 8),
                        AppButton(
                          'Something wrong?',
                          size: ButtonSize.s,
                          variant: ButtonVariant.secondary,
                          onTap: () => showReportCreditSheet(
                            context,
                            ref,
                            creditId: pending.id,
                            title: project.title,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
          if (correction != null) ...[
            const SizedBox(height: 20),
            _Note(
              'You asked: $correction. ${house.name} will send a corrected credit for you to accept.',
            ),
          ],
          if (accepted != null && !project.shared) ...[
            const SizedBox(height: 20),
            _Note(
              'Credit accepted. It becomes public when ${house.name} shares the project.',
            ),
          ],
          if (amendment != null) ...[
            const SizedBox(height: 20),
            _Note(
              'You asked to amend "${credit.role}": $amendment. It stays ${project.shared ? 'public' : 'your credit'} as it is while ${house.name} reviews it.',
            ),
          ],
          if (public) ...[
            const SizedBox(height: 24),
            AppButton(
              'View public project',
              size: ButtonSize.l,
              variant: ButtonVariant.secondary,
              onTap: () => context.push(Paths.project(project.id)),
            ),
          ],
          if (accepted != null && amendment == null && acting == 'self') ...[
            const SizedBox(height: 8),
            Center(
              child: AppButton(
                'Something wrong with this credit?',
                size: ButtonSize.s,
                variant: ButtonVariant.plain,
                onTap: () => showReportCreditSheet(
                  context,
                  ref,
                  creditId: accepted.id,
                  title: project.title,
                  accepted: true,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: Text(text, style: const TextStyle(fontSize: 15, height: 1.4)),
    );
  }
}
