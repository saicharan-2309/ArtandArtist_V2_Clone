import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/stars.dart';
import '../../data/catalog.dart';
import '../../data/profiles.dart';
import '../../data/house.dart';
import '../house/identity_sheet.dart';
import '../shared/report_sheet.dart';
import 'association_screen.dart';
import 'profile_data.dart';
import '../../core/widgets/key_tap.dart';

/// Open to work, from when, and where (`availability`).
/// [fromCreate]: opened from Create, so saving offers "Share as a post".
Future<void> showAvailabilitySheet(
  BuildContext context, {
  bool fromCreate = false,
}) => showAppSheet<void>(
  context,
  title: 'Availability',
  builder: (_) => _AvailabilityBody(outer: context, fromCreate: fromCreate),
);

class _AvailabilityBody extends ConsumerStatefulWidget {
  const _AvailabilityBody({required this.outer, this.fromCreate = false});

  final BuildContext outer;
  final bool fromCreate;

  @override
  ConsumerState<_AvailabilityBody> createState() => _AvailabilityBodyState();
}

class _AvailabilityBodyState extends ConsumerState<_AvailabilityBody> {
  late Availability _a = ref.read(availabilityProvider);
  late final _where = TextEditingController(text: _a.where);

  @override
  void dispose() {
    _where.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _a.from ?? now,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _a = _a.copyWith(from: d));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchRow(
          label: 'Open to work',
          value: _a.open,
          onChanged: (v) => setState(() => _a = _a.copyWith(open: v)),
        ),
        if (_a.open) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              PillChip(
                label: 'From now',
                bold: true,
                on: _a.from == null,
                onTap: () => setState(() => _a = _a.copyWith(fromNow: true)),
              ),
              const SizedBox(width: 8),
              PillChip(
                label: 'From a date',
                bold: true,
                on: _a.from != null,
                onTap: () {
                  if (_a.from == null) {
                    setState(
                      () => _a = _a.copyWith(
                        from: DateTime.now().add(const Duration(days: 7)),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          if (_a.from != null) ...[
            const SizedBox(height: 16),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: _pickDate,
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppColors.fill,
                    borderRadius: BorderRadius.circular(AppRadii.m),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          Fmt.date(_a.from!),
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                      Icon(
                        LucideIcons.calendar,
                        size: 18,
                        color: AppColors.text2,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const FieldLabel('Where'),
          AppField(controller: _where, hint: 'City, and whether you travel'),
        ],
        const SizedBox(height: 20),
        AppButton(
          'Save',
          size: ButtonSize.l,
          expand: true,
          onTap: () {
            ref
                .read(availabilityProvider.notifier)
                .set(_a.copyWith(where: _where.text.trim()));
            Navigator.pop(context);
            if (widget.fromCreate && _a.open) {
              final outer = widget.outer;
              showToast(
                outer,
                "You're open to work",
                actionLabel: 'Share as a post',
                onAction: () => GoRouter.of(outer).push(Paths.composePost),
              );
            }
          },
        ),
      ],
    );
  }
}

/// "Waiting for your confirmation": a credit the viewer can accept or
/// question (`.profile-pending`).
class PendingCreditCard extends ConsumerWidget {
  const PendingCreditCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingCreditsProvider);
    if (pending.isEmpty) return const SizedBox.shrink();
    final c = ref.watch(catalogProvider);
    final corrections = ref.watch(creditCorrectionsProvider);

    return Container(
      // Measured from the prototype: title at 32, poster 16 below it,
      // actions 12 under the poster, the note 24 under the actions.
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 4),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(AppRadii.l),
        border: Border.all(color: AppColors.hairline),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2406141B),
            offset: Offset(0, 8),
            blurRadius: 18,
            spreadRadius: -10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Waiting for your confirmation',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          for (final p in pending) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.s),
                        child: SizedBox(
                          width: 76,
                          height: 96,
                          child: AppPhoto(c.project(p.projectId).media),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(
                              TextSpan(
                                text: c.org(p.orgId).name,
                                children: const [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      child: VerifiedBadge(size: 12),
                                    ),
                                  ),
                                  TextSpan(text: 'credited you'),
                                ],
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.3,
                                color: AppColors.text2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: TapDetector(
                                onTap: () =>
                                    context.push(Paths.association(p.id)),
                                child: Text(
                                  c.project(p.projectId).title,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              p.role,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.35,
                                color: AppColors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (ref.watch(actingProvider) != 'self')
                    AppButton(
                      'Switch to you to respond',
                      size: ButtonSize.s,
                      variant: ButtonVariant.plain,
                      onTap: () => switchActing(context, ref, 'self'),
                    )
                  else if (corrections[p.id] != null)
                    Text(
                      'You asked: ${corrections[p.id]}. ${c.org(p.orgId).name} will send a corrected credit.',
                      style: AppText.meta,
                    )
                  else
                    Row(
                      children: [
                        _SignatureButton(
                          'Accept',
                          onTap: () => acceptCredit(context, ref, p),
                        ),
                        const SizedBox(width: 8),
                        AppButton(
                          'Something wrong?',
                          size: ButtonSize.s,
                          variant: ButtonVariant.plain,
                          onTap: () => showReportCreditSheet(
                            context,
                            ref,
                            creditId: p.id,
                            title: c.project(p.projectId).title,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
          Text(
            'Only credits you accept appear on your profile.',
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: AppColors.text2,
            ),
          ),
          const SizedBox(height: 3),
        ],
      ),
    );
  }
}

/// Soft gradient pill used for signing actions (`.btn--signature`).
class _SignatureButton extends StatelessWidget {
  const _SignatureButton(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              gradient: const LinearGradient(
                colors: [Color(0xFFE9E3F5), Color(0xFFF6E1E3)],
              ),
              border: Border.all(color: const Color(0x2406141B), width: 0.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0F06141B),
                  offset: Offset(0, 1),
                  blurRadius: 2,
                ),
              ],
            ),
            child: Text(
              label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}

/// Questions a credit; the production is asked to correct it (pending) or
/// to amend it (accepted). The credit stays as it is meanwhile (`LO`).
Future<void> showReportCreditSheet(
  BuildContext context,
  WidgetRef ref, {
  required String creditId,
  required String title,
  bool accepted = false,
}) {
  const reasons = [
    'Wrong role',
    'Wrong episodes or dates',
    "I didn't work on this",
    'Name misspelled',
  ];
  String? picked;
  return showAppSheet<void>(
    context,
    title: 'Report credit',
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            accepted
                ? 'The production that issued your credit on $title will review it. Your credit stays public as it is until you accept a revised version.'
                : 'The production that issued $title will review it.',
            style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
          ),
          const SizedBox(height: 16),
          Group(
            children: [
              for (final r in reasons)
                GroupRow(
                  label: r,
                  selected: picked == r,
                  onTap: () => setState(() => picked = r),
                ),
            ],
          ),
          const SizedBox(height: 16),
          AppButton(
            accepted ? 'Ask to amend' : 'Send',
            size: ButtonSize.l,
            expand: true,
            onTap: picked == null
                ? null
                : () {
                    ref
                        .read(
                          accepted
                              ? creditAmendmentsProvider.notifier
                              : creditCorrectionsProvider.notifier,
                        )
                        .ask(creditId, picked!);
                    Navigator.pop(sheet);
                    showToast(
                      context,
                      accepted
                          ? 'Sent to the production. Your credit stays as it is until you accept a change.'
                          : 'Sent to the production. Nothing is public until you accept.',
                    );
                  },
          ),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(
              text: 'Fraud, a fake credit or someone using your identity? ',
              children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: TapDetector(
                      onTap: () {
                        Navigator.pop(sheet);
                        showReportSheet(context, subject: 'Credit on $title');
                      },
                      child: const Text(
                        'Report to Art and Artist',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            style: AppText.meta,
          ),
        ],
      ),
    ),
  );
}

/// A small lock row for projects the viewer is attached to privately.
class PrivateProjectRow extends ConsumerWidget {
  const PrivateProjectRow(this.p, {super.key});

  final PendingCredit p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final asked = ref.watch(creditCorrectionsProvider).containsKey(p.id);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: TapDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push(Paths.association(p.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(AppRadii.s),
                  border: Border.all(color: AppColors.hairline),
                ),
                child: Icon(LucideIcons.lock, size: 14, color: AppColors.text2),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.project(p.projectId).title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${p.workingRole} · ${c.org(p.orgId).name}',
                      style: TextStyle(fontSize: 15, color: AppColors.text2),
                    ),
                    Text(
                      asked ? 'Correction sent' : 'Credit waiting for you',
                      style: TextStyle(fontSize: 15, color: AppColors.text2),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: AppColors.text2),
            ],
          ),
        ),
      ),
    );
  }
}
