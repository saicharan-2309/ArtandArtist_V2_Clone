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
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/house.dart';
import '../../data/user_content.dart';
import '../profile/profile_data.dart';
import 'compose_frame.dart';

/// A screening, workshop or meetup the viewer hosts (`composeEvent`).
class ComposeEventScreen extends ConsumerStatefulWidget {
  const ComposeEventScreen({super.key});

  @override
  ConsumerState<ComposeEventScreen> createState() => _ComposeEventState();
}

class _ComposeEventState extends ConsumerState<ComposeEventScreen> {
  static const _categories = {
    'Screening or premiere': EventType.screening,
    'Workshop or masterclass': EventType.workshop,
    'Meetup or networking': EventType.meetup,
    'Festival or market': EventType.festival,
    'Panel or talk': EventType.workshop,
    'Exhibition': EventType.festival,
    'Other': EventType.meetup,
  };

  final _title = TextEditingController();
  late final _city = TextEditingController(
    text: ref.read(catalogProvider).viewer.city,
  );
  final _venue = TextEditingController();
  final _about = TextEditingController();
  final _capacity = TextEditingController();
  final _link = TextEditingController();
  String? _category;
  DateTime? _date;
  TimeOfDay _start = const TimeOfDay(hour: 18, minute: 30);
  TimeOfDay? _end;
  bool _online = false;
  Media? _cover;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _venue, _about]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _city, _venue, _about, _capacity, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      _title.text.trim().isNotEmpty &&
      _category != null &&
      _date != null &&
      (_online || _venue.text.trim().isNotEmpty) &&
      _about.text.trim().isNotEmpty;

  DateTime _at(TimeOfDay t) =>
      DateTime(_date!.year, _date!.month, _date!.day, t.hour, t.minute);

  void _publish() {
    final user = ref.read(userContentProvider.notifier);
    final id = user.nextId('event');
    user.addEvent(
      AppEvent(
        id: id,
        type: _categories[_category]!,
        title: _title.text.trim(),
        hostId: ref.read(actingProvider) == 'self'
            ? ref.read(catalogProvider).viewer.id
            : ref.read(actingProvider),
        city: _online ? 'Online' : _city.text.trim(),
        venue: _online ? 'Online' : _venue.text.trim(),
        start: _at(_start),
        end: _end == null ? null : _at(_end!),
        summary: _about.text.trim(),
        media: _cover ?? const Media('covers/quiet-hours'),
        capacity: int.tryParse(_capacity.text.trim()),
      ),
    );
    final router = GoRouter.of(context);
    router.pop();
    router.push(Paths.event(id));
    showToast(context, 'Event published');
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(
      profilePersonProvider(ref.watch(catalogProvider).viewer.id),
    );
    String fmt(TimeOfDay t) => t.format(context);

    return ComposeFrame(
      title: 'New event',
      canPublish: _ready,
      onPublish: _publish,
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
              Avatar(me.photo, size: 28, initials: me.initials),
              const SizedBox(width: 8),
              Text(
                'Hosted by ${me.name}',
                style: TextStyle(fontSize: 15, color: AppColors.text2),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const FieldLabel('Event title'),
          AppField(controller: _title, hint: "Writers' Table Read Night"),
          const SizedBox(height: 20),
          const FieldLabel('Event category'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _categories.keys)
                PillChip(
                  label: c,
                  bold: true,
                  on: _category == c,
                  onTap: () => setState(() => _category = c),
                ),
            ],
          ),
          const SizedBox(height: 20),
          FieldCard(
            children: [
              CardPick(
                label: 'Date',
                icon: LucideIcons.calendar,
                value: _date == null ? 'Choose' : Fmt.dayDate(_date!),
                trailingIcon: LucideIcons.calendar,
                onTap: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date ?? now.add(const Duration(days: 7)),
                    firstDate: now,
                    lastDate: now.add(const Duration(days: 365)),
                  );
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
              CardPick(
                label: 'End time (optional)',
                icon: LucideIcons.clock,
                value: _end == null ? 'None' : fmt(_end!),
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
          if (!_online) ...[
            const SizedBox(height: 12),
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
                  hint: 'Name and area',
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          const FieldLabel('What happens'),
          AppField(
            controller: _about,
            maxLines: 6,
            minLines: 3,
            maxLength: 600,
            hint: 'Who is speaking, what to bring, how long it runs.',
          ),
          const SizedBox(height: 12),
          const FieldLabel('Cover', optional: true),
          Pressable(
            onTap: () async {
              final m = await pickSampleStill(context);
              if (m != null) setState(() => _cover = m);
            },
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
                          'Add a cover',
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
          const SizedBox(height: 20),
          const FieldLabel('Attendance'),
          const Text(
            'Request to attend · Free',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          const FieldLabel('Maximum attendees', optional: true),
          AppField(
            controller: _capacity,
            keyboardType: TextInputType.number,
            hint: 'No limit',
          ),
          const SizedBox(height: 16),
          const FieldLabel('More information link', optional: true),
          AppField(
            controller: _link,
            keyboardType: TextInputType.url,
            hint: 'https://',
          ),
          const SizedBox(height: 10),
          Text(
            'You review requests and confirm places in the app. Information links do not register attendees.',
            style: AppText.small,
          ),
          const SizedBox(height: 20),
          AppButton(
            'Publish event',
            size: ButtonSize.l,
            expand: true,
            onTap: _ready ? _publish : null,
          ),
        ],
      ),
    );
  }
}
