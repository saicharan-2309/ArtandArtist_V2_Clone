import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/user_content.dart';
import '../profile/profile_data.dart';
import 'compose_frame.dart';
import '../../shell/desktop.dart' show MouseDrag;
import '../../core/widgets/key_tap.dart';

/// "Looking for someone": an independent collaboration post
/// (`composeCollab`).
class ComposeCollabScreen extends ConsumerStatefulWidget {
  const ComposeCollabScreen({this.project, super.key});

  /// Prefills the project title when adding a role from a project page.
  final String? project;

  @override
  ConsumerState<ComposeCollabScreen> createState() => _ComposeCollabState();
}

class _ComposeCollabState extends ConsumerState<ComposeCollabScreen> {
  static const _roles = [
    'Cinematographer',
    '1st AC',
    'Gaffer',
    'Editor',
    'Colourist',
    'Sound recordist',
    'Actor',
  ];
  static const _types = [
    'Short film',
    'Feature film',
    'Web series',
    'Music video',
    'Ad film',
    'Documentary',
  ];

  final _role = TextEditingController();
  late final _title = TextEditingController(text: widget.project ?? '');
  late final _city = TextEditingController(
    text: ref.read(catalogProvider).viewer.city,
  );
  final _amount = TextEditingController();
  final _details = TextEditingController();
  String _type = 'Short film';
  String _unit = 'flat';
  String _pay = 'Paid';
  DateTime? _start;
  DateTime? _end;
  bool _messages = false;
  Media? _cover;

  @override
  void initState() {
    super.initState();
    for (final c in [_role, _title, _city]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_role, _title, _city, _amount, _details]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready => _missing.isEmpty;

  /// What still blocks publishing, as the prototype lists it (`ZI`).
  List<String> get _missing => [
    if (_role.text.trim().isEmpty) 'a role',
    if (_title.text.trim().isEmpty) 'a project title',
    if (_start == null) 'a start date',
    if (_city.text.trim().isEmpty) 'a location',
  ];

  bool get _dirty =>
      _role.text.isNotEmpty ||
      _title.text.isNotEmpty ||
      _details.text.isNotEmpty ||
      _start != null ||
      _cover != null;

  Future<void> _close() async {
    if (!_dirty || await confirmDiscard(context, title: 'Discard?')) {
      if (mounted) context.pop();
    }
  }

  Future<void> _date(bool start) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (start ? _start : _end) ?? _start ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
    );
    if (d == null) return;
    setState(() {
      if (start) {
        _start = d;
        if (_end != null && _end!.isBefore(d)) _end = null;
      } else {
        _end = d;
      }
    });
  }

  void _publish() {
    final me = ref.read(catalogProvider).viewer;
    final acting = ref.read(actingProvider);
    final user = ref.read(userContentProvider.notifier);
    final id = user.nextId('collab');
    final amount = _amount.text.trim();
    final unit = _unit == 'flat' ? '' : ' $_unit';
    final dates = _end == null
        ? 'From ${Fmt.date(_start!)}'
        : '${Fmt.date(_start!)} – ${Fmt.date(_end!)}';
    user.addOpportunity(
      Opportunity(
        id: id,
        kind: OpportunityKind.collab,
        role: _role.text.trim(),
        project: _title.text.trim(),
        projectType: _type,
        authorId: acting == 'self' ? me.id : null,
        orgId: acting == 'self' ? null : acting,
        allowDM: _messages,
        city: _city.text.trim(),
        dates: dates,
        compensation: _pay == 'Paid'
            ? (amount.isEmpty ? 'Paid' : '₹$amount$unit')
            : _pay,
        paid: _pay == 'Paid',
        stage: 'In development',
        about: _details.text.trim().isEmpty
            ? 'Details to follow.'
            : _details.text.trim(),
        // No stock photo: someone else's picture would look like theirs.
        media: _cover ?? const Media(''),
        postedAgo: 'now',
        closesInDays: 14,
      ),
    );
    // The prototype returns Home once it is published.
    showToast(context, 'Collaboration is live');
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(
      profilePersonProvider(ref.watch(catalogProvider).viewer.id),
    );
    final c = ref.watch(catalogProvider);
    final acting = ref.watch(actingProvider);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: ComposeFrame(
        title: 'Looking for someone',
        canPublish: _ready,
        onPublish: _publish,
        onClose: _close,
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpace.gutter,
            0,
            AppSpace.gutter,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (acting == 'self')
                  Avatar(me.photo, size: 28, initials: me.initials)
                else
                  OrgMark(
                    c.org(acting).initials,
                    logo: c.org(acting).logo,
                    size: 28,
                  ),
                const SizedBox(width: 8),
                Text(
                  acting == 'self' ? me.name : c.org(acting).name,
                  style: const TextStyle(fontSize: 15),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Center(
              child: Pressable(
                semanticLabel: 'Add a cover',
                onTap: () async {
                  final m = await pickSampleStill(context);
                  if (m != null) setState(() => _cover = m);
                },
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    color: AppColors.fill,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _cover == null
                      ? Icon(
                          LucideIcons.imagePlus,
                          size: 24,
                          color: AppColors.text2,
                        )
                      : AppPhoto(_cover),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const FieldLabel('Who do you need?'),
            TextField(
              controller: _role,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: 'e.g. Gaffer',
                hintStyle: TextStyle(color: AppColors.text3),
                filled: true,
                fillColor: AppColors.fill,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 18,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.l),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (_role.text.isEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 36,
                child: MouseDrag(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final r in _roles) ...[
                        PillChip(
                          label: r,
                          bold: true,
                          on: _role.text == r,
                          onTap: () => _role.text = r,
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            FieldCard(
              children: [
                CardInput(
                  label: 'Project title',
                  controller: _title,
                  hint: 'Working title',
                ),
                CardPick(
                  label: 'Type',
                  value: _type,
                  onTap: () async {
                    final t = await pickOne(
                      context,
                      title: 'Type',
                      options: _types,
                      current: _type,
                    );
                    if (t != null) setState(() => _type = t);
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            FieldCard(
              children: [
                CardPick(
                  label: 'Start',
                  value: _start == null ? 'Choose' : Fmt.date(_start!),
                  trailingIcon: LucideIcons.calendar,
                  leading: const Icon(Icons.circle, size: 10),
                  onTap: () => _date(true),
                ),
                CardPick(
                  label: 'End',
                  value: _end == null ? 'Choose' : Fmt.date(_end!),
                  trailingIcon: LucideIcons.calendar,
                  leading: const Icon(Icons.circle_outlined, size: 10),
                  onTap: () => _date(false),
                ),
              ],
            ),
            const SizedBox(height: 24),
            FieldCard(
              children: [
                CardInput(
                  label: 'Location',
                  controller: _city,
                  icon: LucideIcons.mapPin,
                ),
                CardInput(
                  label: 'Amount (₹)',
                  controller: _amount,
                  hint: 'Optional',
                  icon: LucideIcons.indianRupee,
                  keyboardType: TextInputType.number,
                  trailing: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _MiniPick(
                          value: _unit,
                          onTap: () async {
                            final u = await pickOne(
                              context,
                              title: 'Per',
                              options: const [
                                '/ day',
                                'flat',
                                '/ week',
                                '/ month',
                              ],
                              current: _unit,
                            );
                            if (u != null) setState(() => _unit = u);
                          },
                        ),
                        const SizedBox(width: 16),
                        _MiniPick(
                          value: _pay,
                          onTap: () async {
                            final p = await pickOne(
                              context,
                              title: 'Pay',
                              options: const [
                                'Paid',
                                'Unpaid',
                                'Deferred',
                                'Negotiable',
                              ],
                              current: _pay,
                            );
                            if (p != null) setState(() => _pay = p);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                CardInput(
                  label: 'Details',
                  controller: _details,
                  hint: 'Optional',
                  maxLines: 5,
                ),
              ],
            ),
            const SizedBox(height: 24),
            SwitchRow(
              label: 'Allow messages',
              value: _messages,
              onChanged: (v) => setState(() => _messages = v),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _messages
                    ? 'Anyone can message you about this.'
                    : 'People send interest. You choose who to message.',
                style: AppText.small,
              ),
            ),
            if (!_ready)
              Padding(
                padding: EdgeInsets.only(top: 28),
                child: Text(
                  'To publish, add ${_missing.length == 1 ? _missing.first : '${_missing.sublist(0, _missing.length - 1).join(', ')} and ${_missing.last}'}.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: AppColors.text2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniPick extends StatelessWidget {
  const _MiniPick({required this.value, required this.onTap});

  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: TapDetector(
        onTap: onTap,
        child: Row(
          children: [
            Text(value, style: TextStyle(fontSize: 17, color: AppColors.text2)),
            Icon(LucideIcons.chevronDown, size: 16, color: AppColors.text2),
          ],
        ),
      ),
    );
  }
}
