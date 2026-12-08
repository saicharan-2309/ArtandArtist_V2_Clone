import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/events.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/user_content.dart';
import 'compose_frame.dart';
import '../../core/widgets/key_tap.dart';

/// Crafts an event can be for (`sn`), shown in "Who this is for".
const eventCrafts = [
  'Direction',
  'Writing',
  'Acting',
  'Cinematography',
  'Camera crew',
  'Lighting',
  'Editing',
  'Colour',
  'Sound',
  'Music',
  'Production design',
  'Costume',
  'Make-up & hair',
  'VFX & animation',
  'Production',
];

final _auditions = RegExp(
  r'\b(auditions?|casting calls?|open casting|screen tests?)\b',
  caseSensitive: false,
);
final _minors = RegExp(
  r'\b(kids?|children|child actors?|under[- ]?18|minors?|teen(s|agers)?|ages? \d{1,2} ?(to|-) ?1[0-7])\b',
  caseSensitive: false,
);
const _auditionsError =
    'Auditions and casting are roles, not events. Open a role instead.';
final _https = RegExp(r'^https://[^\s]+\.[^\s]+');

/// A screening, workshop or meetup the viewer hosts, new or edited
/// (`composeEvent`).
class ComposeEventScreen extends ConsumerStatefulWidget {
  const ComposeEventScreen({this.editId, this.projectId, super.key});

  /// An event the viewer runs, reopened to change it.
  final String? editId;

  /// A project the new event belongs to (a screening, usually).
  final String? projectId;

  @override
  ConsumerState<ComposeEventScreen> createState() => _ComposeEventState();
}

class _ComposeEventState extends ConsumerState<ComposeEventScreen> {
  late final AppEvent? _editing = widget.editId == null
      ? null
      : ref.read(catalogProvider).event(widget.editId!);
  late final Project? _project = () {
    final id = _editing?.projectId ?? widget.projectId;
    return id == null ? null : ref.read(catalogProvider).project(id);
  }();

  late final _title = TextEditingController(
    text:
        _editing?.title ??
        (_project == null ? '' : '${_project.title}: screening'),
  );
  late final _city = TextEditingController(
    text: _editing?.city ?? ref.read(catalogProvider).viewer.city,
  );
  late final _venue = TextEditingController(
    text: _editing == null || _editing.online ? '' : _editing.venue,
  );
  late final _about = TextEditingController(text: _editing?.summary ?? '');
  late final _capacity = TextEditingController(
    text: _editing?.capacity?.toString() ?? '',
  );
  late final _link = TextEditingController(text: _editing?.link ?? '');
  late final _joining = TextEditingController(text: _editing?.joiningUrl ?? '');
  late EventType? _type =
      _editing?.type ?? (_project == null ? null : EventType.screening);
  late DateTime? _date = _editing?.start;
  late TimeOfDay _start = _editing == null
      ? const TimeOfDay(hour: 18, minute: 30)
      : TimeOfDay.fromDateTime(_editing.start);
  late DateTime? _endDate = _editing?.end;
  late TimeOfDay? _end = _editing?.end == null
      ? null
      : TimeOfDay.fromDateTime(_editing!.end!);
  late bool _showEnd = _end != null;
  late bool _online = _editing?.online ?? false;
  late Media? _cover = _editing?.hasCover == true ? _editing!.media : null;
  late final Set<String> _audience = {...?_editing?.audience};
  bool _showAudience = false;
  bool _tried = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    for (final c in [
      _title,
      _venue,
      _about,
      _city,
      _capacity,
      _link,
      _joining,
    ]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _city,
      _venue,
      _about,
      _capacity,
      _link,
      _joining,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  DateTime _at(DateTime day, TimeOfDay t) =>
      DateTime(day.year, day.month, day.day, t.hour, t.minute);

  DateTime? get _startAt => _date == null ? null : _at(_date!, _start);
  DateTime? get _endAt =>
      _end == null || _date == null ? null : _at(_endDate ?? _date!, _end!);
  int? get _cap => int.tryParse(_capacity.text.trim());

  /// The prototype's checks (`Eg`), keyed by field.
  Map<String, String> get _errors {
    final e = <String, String>{};
    final title = _title.text.trim();
    final text = '$title ${_about.text}';
    if (_type == null) e['type'] = 'Choose what kind of event this is.';
    if (title.isEmpty) {
      e['title'] = 'Give your event a title.';
    } else if (title.length > 80) {
      e['title'] = 'Keep the title under 80 characters.';
    }
    if (_auditions.hasMatch(text)) {
      e['title'] = _auditionsError;
    } else if (_minors.hasMatch(text)) {
      e['title'] =
          'Events on Art and Artist are for adults (18 and over). Work involving children goes through a role, where the guardian responds.';
    }
    if (_about.text.trim().isEmpty) {
      e['summary'] = 'Say in a sentence or two what happens.';
    }
    if (_cover == null) e['cover'] = 'Add a cover image for your event.';
    if (!_online && _city.text.trim().isEmpty) e['city'] = 'Add the city.';
    if (!_online && _venue.text.trim().isEmpty) e['venue'] = 'Add the venue.';
    final start = _startAt;
    if (start == null) {
      e['start'] = 'Choose a date and time.';
    } else if (!start.isAfter(DateTime.now())) {
      e['start'] = 'Choose a date and time in the future.';
    }
    final end = _endAt;
    if (end != null && (start == null || !end.isAfter(start))) {
      e['end'] = 'End time must be after the start.';
    }
    final cap = _capacity.text.trim();
    if (cap.isNotEmpty && (_cap == null || _cap! < 1)) {
      e['capacity'] = 'Enter a whole number of places, at least 1.';
    } else if (_editing != null &&
        _cap != null &&
        _cap! < confirmedCount(_editing.id, ref.read(eventRequestsProvider))) {
      e['capacity'] =
          'Keep capacity at or above the number of confirmed attendees.';
    }
    if (_online &&
        _joining.text.trim().isNotEmpty &&
        !_https.hasMatch(_joining.text.trim())) {
      e['joiningUrl'] = 'Use a full https:// meeting link.';
    }
    if (_link.text.trim().isNotEmpty && !_https.hasMatch(_link.text.trim())) {
      e['link'] = 'Use a full web address starting with https://';
    }
    return e;
  }

  String? _err(String key) => _tried ? _errors[key] : null;

  bool get _dirty =>
      _title.text.isNotEmpty ||
      _venue.text.isNotEmpty ||
      _about.text.isNotEmpty ||
      _date != null ||
      _link.text.isNotEmpty ||
      _capacity.text.isNotEmpty ||
      _cover != null ||
      _joining.text.isNotEmpty;

  Future<void> _close() async {
    if (!_dirty || await confirmDiscard(context)) {
      if (mounted) context.pop();
    }
  }

  /// Every event has a cover: it's the banner on its page and cards.
  Future<void> _pickCover() async {
    final m = await pickSampleStill(context);
    if (m != null && mounted) setState(() => _cover = m);
  }

  void _publish() {
    setState(() {
      _tried = true;
      _formError = null;
    });
    if (_errors.isNotEmpty) return;
    final c = ref.read(catalogProvider);
    final hostId = _editing?.hostId ?? actingParty(ref.read(actingProvider));
    final online = _online;
    final fields = (
      type: _type!,
      title: _title.text.trim(),
      city: online ? '' : _city.text.trim(),
      venue: online ? 'Online' : _venue.text.trim(),
      summary: _about.text.trim(),
      joining: online && _joining.text.trim().isNotEmpty
          ? _joining.text.trim()
          : null,
      link: _link.text.trim().isEmpty ? null : _link.text.trim(),
    );
    final edit = _editing;
    if (edit != null) {
      if (!canManageEvent(ref.read(actingProvider), edit)) {
        setState(
          () => _formError =
              'Could not save. Check your organiser identity and confirmed places.',
        );
        return;
      }
      ref
          .read(eventEditsProvider.notifier)
          .set(
            c
                .event(edit.id)
                .copyWith(
                  type: fields.type,
                  title: fields.title,
                  city: fields.city,
                  venue: fields.venue,
                  summary: fields.summary,
                  start: _startAt,
                  end: () => _endAt,
                  capacity: () => _cap,
                  online: online,
                  joiningUrl: () => fields.joining,
                  link: () => fields.link,
                  audience: [..._audience],
                  media: _cover,
                  hasCover: _cover != null || edit.hasCover,
                  changed: true,
                ),
          );
      showToast(context, 'Event updated.');
      context.pop();
      return;
    }
    final user = ref.read(userContentProvider.notifier);
    final id = user.nextId('event');
    user.addEvent(
      AppEvent(
        id: id,
        type: fields.type,
        title: fields.title,
        hostId: hostId,
        projectId: _project?.id,
        city: fields.city,
        venue: fields.venue,
        start: _startAt!,
        end: _endAt,
        summary: fields.summary,
        media: _cover ?? _project?.media ?? const Media('covers/quiet-hours'),
        hasCover: _cover != null,
        capacity: _cap,
        online: online,
        joiningUrl: fields.joining,
        link: fields.link,
        audience: [..._audience],
      ),
    );
    final router = GoRouter.of(context);
    showToast(context, 'Event published. Requests are open.');
    router.pushReplacement(Paths.event(id));
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final hostId = _editing?.hostId ?? actingParty(ref.watch(actingProvider));
    String fmt(TimeOfDay t) => t.format(context);
    Future<DateTime?> pickDate(DateTime? current) {
      final now = DateTime.now();
      return showDatePicker(
        context: context,
        initialDate: current ?? now.add(const Duration(days: 7)),
        firstDate: DateTime(now.year, now.month, now.day),
        lastDate: now.add(const Duration(days: 365)),
      );
    }

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: ComposeFrame(
        title: _editing == null ? 'New event' : 'Edit event',
        canPublish: true,
        publishLabel: _editing == null ? 'Publish event' : 'Save event',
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
                PartyAvatar(hostId, size: 28),
                const SizedBox(width: 8),
                Text(
                  'Hosted by ${c.ownerName(hostId)}',
                  style: TextStyle(fontSize: 15, color: AppColors.text2),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const FieldLabel('Event title'),
            AppField(
              controller: _title,
              maxLength: 80,
              hint: 'Writers’ Table Read Night',
              errorText: _err('title'),
            ),
            if (_err('title') == _auditionsError) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  'Create a Role',
                  variant: ButtonVariant.secondary,
                  onTap: () {
                    context.pop();
                    context.push(Paths.newProject);
                  },
                ),
              ),
            ],
            const SizedBox(height: 20),
            const FieldLabel('Event category'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in EventType.values)
                  PillChip(
                    label: t.kind,
                    bold: true,
                    on: _type == t,
                    onTap: () => setState(() => _type = t),
                  ),
              ],
            ),
            FieldError(_err('type')),
            if (_project != null) ...[
              const SizedBox(height: 10),
              Text('Linked to ${_project.title}', style: AppText.meta),
            ],
            const SizedBox(height: 20),
            FieldCard(
              children: [
                CardPick(
                  label: 'Date',
                  icon: LucideIcons.calendar,
                  value: _date == null ? 'Choose' : Fmt.dayDate(_date!),
                  trailingIcon: LucideIcons.calendar,
                  onTap: () async {
                    final d = await pickDate(_date);
                    if (d != null) setState(() => _date = d);
                  },
                ),
                CardPick(
                  label: 'Start time',
                  icon: LucideIcons.clock,
                  value: fmt(_start),
                  trailingIcon: LucideIcons.clock,
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: _start,
                    );
                    if (t != null) setState(() => _start = t);
                  },
                ),
              ],
            ),
            FieldError(_err('start')),
            const SizedBox(height: 12),
            _Disclosure(
              label:
                  'End time (optional)${_end == null ? '' : ' · ${fmt(_end!)}'}',
              open: _showEnd,
              onToggle: () => setState(() => _showEnd = !_showEnd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FieldCard(
                    children: [
                      CardPick(
                        label: 'End date',
                        value: (_endDate ?? _date) == null
                            ? 'Choose'
                            : Fmt.dayDate((_endDate ?? _date)!),
                        trailingIcon: LucideIcons.calendar,
                        onTap: () async {
                          final d = await pickDate(_endDate ?? _date);
                          if (d != null) setState(() => _endDate = d);
                        },
                      ),
                      CardPick(
                        label: 'End time',
                        value: _end == null ? 'Choose' : fmt(_end!),
                        trailingIcon: LucideIcons.clock,
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime:
                                _end ??
                                TimeOfDay(
                                  hour: (_start.hour + 2) % 24,
                                  minute: _start.minute,
                                ),
                          );
                          if (t != null) setState(() => _end = t);
                        },
                      ),
                    ],
                  ),
                  if (_end != null)
                    AppButton(
                      'Remove end time',
                      variant: ButtonVariant.plain,
                      onTap: () => setState(() {
                        _end = null;
                        _endDate = null;
                      }),
                    ),
                  FieldError(_err('end')),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const FieldLabel('Location'),
            Row(
              children: [
                PillChip(
                  label: 'In person',
                  bold: true,
                  on: !_online,
                  onTap: () => setState(() => _online = false),
                ),
                const SizedBox(width: 8),
                PillChip(
                  label: 'Online',
                  bold: true,
                  on: _online,
                  onTap: () => setState(() => _online = true),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!_online) ...[
              FieldCard(
                children: [
                  CardInput(
                    label: 'City',
                    controller: _city,
                    icon: LucideIcons.mapPin,
                  ),
                  CardInput(
                    label: 'Venue',
                    controller: _venue,
                    hint: 'Venue name and address',
                  ),
                ],
              ),
              FieldError(_err('city') ?? _err('venue')),
            ] else ...[
              const FieldLabel('Joining link', optional: true),
              AppField(
                controller: _joining,
                keyboardType: TextInputType.url,
                hint: 'https://',
                errorText: _err('joiningUrl'),
              ),
              const SizedBox(height: 6),
              Text(
                'Only confirmed attendees can see this link.',
                style: AppText.meta,
              ),
            ],
            const SizedBox(height: 20),
            const FieldLabel('What happens'),
            AppField(
              controller: _about,
              maxLines: 6,
              minLines: 4,
              hint: 'What is it, who is it for, and what should people expect?',
              errorText: _err('summary'),
            ),
            const SizedBox(height: 20),
            const FieldLabel('Cover'),
            Pressable(
              onTap: _pickCover,
              child: Container(
                height: _cover == null ? 64 : 180,
                decoration: BoxDecoration(
                  color: AppColors.fill,
                  borderRadius: BorderRadius.circular(AppRadii.m),
                ),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: _cover == null
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.imagePlus, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'Add cover',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    : AppPhoto(_cover),
              ),
            ),
            if (_cover != null)
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  'Change image',
                  variant: ButtonVariant.plain,
                  onTap: _pickCover,
                ),
              )
            else
              FieldError(_err('cover')),
            const SizedBox(height: 16),
            _Disclosure(
              label:
                  'Who this is for · ${_audience.isEmpty ? 'Everyone' : '${_audience.length} crafts'}',
              open: _showAudience,
              onToggle: () => setState(() => _showAudience = !_showAudience),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Helps people understand relevance. Anyone can request a place.',
                    style: AppText.meta,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      PillChip(
                        label: 'Everyone',
                        on: _audience.isEmpty,
                        onTap: () => setState(_audience.clear),
                      ),
                      for (final craft in eventCrafts)
                        PillChip(
                          label: craft,
                          on: _audience.contains(craft),
                          onTap: () => setState(
                            () => _audience.contains(craft)
                                ? _audience.remove(craft)
                                : _audience.add(craft),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FieldCard(
              children: [
                CardPick(
                  label: 'Attendance',
                  value: 'Request to attend · Free',
                  trailingIcon: LucideIcons.dot,
                ),
                CardInput(
                  label: 'Maximum attendees (optional)',
                  controller: _capacity,
                  keyboardType: TextInputType.number,
                  hint: 'No limit set',
                ),
                CardInput(
                  label: 'More information link (optional)',
                  controller: _link,
                  icon: LucideIcons.link,
                  keyboardType: TextInputType.url,
                  hint: 'https://',
                ),
              ],
            ),
            FieldError(_err('capacity') ?? _err('link')),
            const SizedBox(height: 10),
            Text(
              'You review requests and confirm places in Art and Artist. Information links do not register attendees.',
              style: AppText.small,
            ),
            FieldError(_formError),
            const SizedBox(height: 20),
            AppButton(
              _editing == null ? 'Publish event' : 'Save changes',
              size: ButtonSize.l,
              expand: true,
              onTap: _publish,
            ),
          ],
        ),
      ),
    );
  }
}

/// A tappable summary that opens extra fields (`<details class=ev-extra>`).
class _Disclosure extends StatelessWidget {
  const _Disclosure({
    required this.label,
    required this.open,
    required this.onToggle,
    required this.child,
  });

  final String label;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    Icon(
                      open ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (open) child,
      ],
    );
  }
}
