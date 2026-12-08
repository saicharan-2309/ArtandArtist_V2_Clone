import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/key_tap.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/personal.dart';
import '../../data/world.dart';

/// Whether the person is one of Art and Artist's moderators (they see the
/// Reports screen; the database decides, see the moderation tools migration).
final amModeratorProvider = FutureProvider<bool>((ref) async {
  if (ref.watch(personalProvider) == null) return false;
  try {
    return await Supabase.instance.client.rpc<bool>('am_moderator');
  } catch (_) {
    return false;
  }
});

/// One report, as moderators see it.
class ModReport {
  ModReport(Map<String, dynamic> r)
    : id = r['id'] as String,
      sent = DateTime.parse(r['sent'] as String),
      reason = r['reason'] as String? ?? '',
      details = (r['details'] as String? ?? '').trim(),
      subject = r['subject'] as String? ?? '',
      closed = r['status'] == 'closed',
      action = r['action'] as String?,
      reporter = r['reporter_name'] as String? ?? 'A member who has left',
      target = r['target_name'] as String?,
      targetType = r['target_type'] as String? ?? '',
      itemType = r['item_type'] as String?,
      itemText = (r['item_text'] as String?)?.trim(),
      resolvedBy = r['resolved_by_name'] as String?,
      note = r['note'] as String?;

  final String id;
  final DateTime sent;
  final String reason;
  final String details;
  final String subject;
  final bool closed;
  final String? action;
  final String reporter;
  final String? target;
  final String targetType;
  final String? itemType;
  final String? itemText;
  final String? resolvedBy;
  final String? note;

  /// What the report is about, in words ("Ravi Kumar's post").
  String get about {
    final who = target ?? 'Someone';
    return switch (itemType) {
      'post' => "$who's post",
      'review' => "$who's review",
      'role' => 'A role by $who',
      'event' => 'An event by $who',
      'project' => 'A project by $who',
      _ => switch (targetType) {
        'conversation' => 'A chat',
        'house' => '$who (production house)',
        'person' => '$who (profile)',
        _ => subject,
      },
    };
  }

  bool get removable =>
      const {'post', 'review', 'role', 'event', 'project'}.contains(itemType);
}

final _reportsProvider = FutureProvider.autoDispose
    .family<List<ModReport>, bool>((ref, openOnly) async {
      final rows = await Supabase.instance.client.rpc<List<dynamic>>(
        'moderation_reports',
        params: {'open_only': openOnly},
      );
      return [for (final r in rows) ModReport(r as Map<String, dynamic>)];
    });

/// Reports members sent, for moderators: what was reported and why, and a
/// decision for each (remove it, warn the person, or no action).
class ModerationScreen extends ConsumerStatefulWidget {
  const ModerationScreen({super.key});

  @override
  ConsumerState<ModerationScreen> createState() => _ModerationScreenState();
}

class _ModerationScreenState extends ConsumerState<ModerationScreen> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final allowed = ref.watch(amModeratorProvider);
    final reports = ref.watch(_reportsProvider(_open));
    return PageScaffold(
      title: 'Reports',
      body: allowed.value != true
          ? Center(
              child: allowed.isLoading
                  ? const CircularProgressIndicator.adaptive()
                  : Text(
                      'Only Art and Artist moderators see reports.',
                      style: AppText.meta,
                    ),
            )
          : RefreshIndicator.adaptive(
              onRefresh: () => ref.refresh(_reportsProvider(_open).future),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  4,
                  AppSpace.gutter,
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  Row(
                    children: [
                      for (final (label, open) in [
                        ('Open', true),
                        ('Closed', false),
                      ]) ...[
                        ChoiceChip(
                          label: Text(label),
                          selected: _open == open,
                          onSelected: (_) => setState(() => _open = open),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...switch (reports) {
                    AsyncData(:final value) when value.isEmpty => [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48),
                        child: Text(
                          _open
                              ? 'No open reports. New ones notify every moderator.'
                              : 'No closed reports yet.',
                          textAlign: TextAlign.center,
                          style: AppText.meta,
                        ),
                      ),
                    ],
                    AsyncData(:final value) => [
                      for (final r in value) _ReportCard(r, onDone: _refresh),
                    ],
                    AsyncError() => [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48),
                        child: Text(
                          "Couldn't load reports. Pull down to try again.",
                          textAlign: TextAlign.center,
                          style: AppText.meta,
                        ),
                      ),
                    ],
                    _ => [
                      const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(
                          child: CircularProgressIndicator.adaptive(),
                        ),
                      ),
                    ],
                  },
                ],
              ),
            ),
    );
  }

  void _refresh() {
    ref.invalidate(_reportsProvider(true));
    ref.invalidate(_reportsProvider(false));
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard(this.r, {required this.onDone});

  final ModReport r;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final outcome = switch (r.action) {
      'removed' => 'Removed',
      'warned' => 'Warned',
      'dismissed' => 'No action needed',
      _ => 'Closed',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TapDetector(
        onTap: r.closed ? null : () => _decide(context),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: AppDecor.card(radius: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.reason,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(r.about, style: AppText.meta),
              if (r.itemText case final t? when t.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.fill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(t, maxLines: 6, overflow: TextOverflow.ellipsis),
                ),
              ],
              if (r.details.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '“${r.details}”',
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.text2),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                'Reported by ${r.reporter} · ${_when(r.sent)}',
                style: AppText.small,
              ),
              if (r.closed)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    [
                      outcome,
                      if (r.resolvedBy != null) 'by ${r.resolvedBy}',
                      if (r.note case final n? when n.isNotEmpty) '“$n”',
                    ].join(' · '),
                    style: AppText.small.copyWith(fontWeight: FontWeight.w600),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Tap to decide',
                    style: AppText.small.copyWith(
                      color: AppColors.brand,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _decide(BuildContext context) => showAppSheet<void>(
    context,
    title: r.reason,
    builder: (sheet) => _Decide(r, outer: context, onDone: onDone),
  );
}

class _Decide extends StatefulWidget {
  const _Decide(this.r, {required this.outer, required this.onDone});

  final ModReport r;
  final BuildContext outer;
  final VoidCallback onDone;

  @override
  State<_Decide> createState() => _DecideState();
}

class _DecideState extends State<_Decide> {
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _go(String decision) async {
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc<void>(
        'resolve_report',
        params: {
          'report': widget.r.id,
          'decision': decision,
          'moderator_note': _note.text.trim(),
        },
      );
      if (!mounted || !widget.outer.mounted) return;
      showToast(widget.outer, switch (decision) {
        'removed' => 'Removed. The person and the reporter were told.',
        'warned' => 'Warning sent. The reporter was thanked.',
        _ => 'Closed. The reporter was thanked.',
      });
      Navigator.pop(context);
      widget.onDone();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, "That didn't work. Try again.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final who = r.target ?? 'them';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(r.about, style: AppText.meta),
        const SizedBox(height: 14),
        const FieldLabel('Note for the moderators (optional)'),
        AppField(controller: _note, hint: 'Why you decided this'),
        const SizedBox(height: 16),
        if (r.removable) ...[
          AppButton(
            'Remove it and warn $who',
            variant: ButtonVariant.solidDanger,
            size: ButtonSize.l,
            expand: true,
            onTap: _busy ? null : () => _go('removed'),
          ),
          const SizedBox(height: 8),
        ],
        if (r.target != null) ...[
          AppButton(
            'Warn $who',
            variant: ButtonVariant.outline,
            size: ButtonSize.l,
            expand: true,
            onTap: _busy ? null : () => _go('warned'),
          ),
          const SizedBox(height: 8),
        ],
        AppButton(
          'No action needed',
          variant: ButtonVariant.plain,
          expand: true,
          onTap: _busy ? null : () => _go('dismissed'),
        ),
        const SizedBox(height: 8),
        Text(
          'Either way the reporter is thanked, and every moderator sees the '
          'decision under Closed.',
          style: AppText.small,
        ),
      ],
    );
  }
}

/// "just now", "5m ago", "2d ago".
String _when(DateTime t) {
  final ago = WorldRepository.ago(t);
  return ago == 'now' ? 'just now' : '$ago ago';
}
