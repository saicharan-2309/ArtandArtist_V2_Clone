import '../../core/widgets/app_photo.dart';
import '../../core/widgets/media_pick.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import 'house_routes.dart';
import 'identity_sheet.dart';

/// Set up a production house in three steps (`houseSetup`).
class HouseSetupScreen extends ConsumerStatefulWidget {
  const HouseSetupScreen({super.key});

  @override
  ConsumerState<HouseSetupScreen> createState() => _HouseSetupState();
}

class _HouseSetupState extends ConsumerState<HouseSetupScreen> {
  int _step = 1;
  final _name = TextEditingController();
  final _about = TextEditingController();
  final _link = TextEditingController();
  final _role = TextEditingController();
  String? _city;
  final Set<String> _makes = {};
  bool _authorised = false;

  /// A photo of the registration or GST certificate.
  Media? _document;

  /// The house just created; shows the "is set up" page.
  String? _created;

  static const _cities = [
    'Hyderabad',
    'Mumbai',
    'Chennai',
    'Kochi',
    'Bengaluru',
    'Kolkata',
  ];
  static const _kinds = [
    'Features',
    'Series',
    'Ads',
    'Documentary',
    'Music videos',
    'Shorts',
  ];

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _about, _role]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _about, _link, _role]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _initials {
    final w = _name.text
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .take(2);
    return w.isEmpty ? 'NH' : w.map((e) => e[0].toUpperCase()).join();
  }

  Widget _done(String id) {
    final house = ref.watch(catalogProvider).org(id);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            40,
            AppSpace.gutter,
            32,
          ),
          children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.fill,
                shape: BoxShape.circle,
              ),
              child: const Icon(LucideIcons.hourglass, size: 32),
            ),
            const SizedBox(height: 20),
            Text(
              '${house.name} is set up',
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.34,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Verification pending. You can edit your page and prepare private projects.',
              style: TextStyle(fontSize: 17, height: 1.4),
            ),
            const SizedBox(height: 16),
            for (final line in const [
              'Public roles unlock after verification',
              'Credits unlock after verification',
              'Sharing projects on Art and Artist unlocks after verification',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Icon(
                        LucideIcons.lock,
                        size: 14,
                        color: AppColors.text2,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        line,
                        style: TextStyle(fontSize: 15, color: AppColors.text2),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            AppButton(
              'Switch to ${house.name}',
              size: ButtonSize.l,
              expand: true,
              onTap: () {
                switchActing(context, ref, id);
                context.pop();
                context.go('/home');
                showToast(context, 'Now acting for ${house.name}');
              },
            ),
            const SizedBox(height: 10),
            AppButton(
              'Stay as myself',
              size: ButtonSize.l,
              expand: true,
              variant: ButtonVariant.secondary,
              onTap: () => context.pop(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_created case final id?) return _done(id);
    final name = _name.text.trim().isEmpty ? 'your house' : _name.text.trim();
    final (title, body, ready, cta) = switch (_step) {
      1 => (
        'Set up a production house',
        _details(),
        _name.text.trim().isNotEmpty && _city != null && _makes.isNotEmpty,
        'Continue',
      ),
      2 => (
        'About $name',
        _aboutStep(),
        _about.text.trim().isNotEmpty,
        'Continue',
      ),
      _ => (
        'Verification',
        _verify(name),
        _authorised && _role.text.trim().isNotEmpty,
        'Submit for verification',
      ),
    };

    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              0,
              AppSpace.gutter,
              32,
            ),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    padding: EdgeInsets.zero,
                    icon: const Icon(LucideIcons.chevronLeft, size: 26),
                    onPressed: () =>
                        _step == 1 ? context.pop() : setState(() => _step--),
                  ),
                  const Spacer(),
                  Text(
                    'Step $_step of 3',
                    style: TextStyle(fontSize: 15, color: AppColors.text2),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 16),
              body,
              const SizedBox(height: 24),
              AppButton(
                cta,
                size: ButtonSize.l,
                expand: true,
                onTap: !ready
                    ? null
                    : _step < 3
                    ? () => setState(() => _step++)
                    : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _details() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Add your house details to get started.',
        style: TextStyle(fontSize: 16, color: AppColors.text2),
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          OrgMark(_initials, size: 72),
          const SizedBox(width: 16),
          TextButton.icon(
            onPressed: () =>
                showToast(context, 'Logo upload arrives with media storage'),
            icon: Icon(LucideIcons.imagePlus, size: 18, color: AppColors.text),
            label: Text(
              'Add logo',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      const FieldLabel('Name'),
      AppField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        hint: 'As it appears on screen',
      ),
      const SizedBox(height: 20),
      const FieldLabel('City'),
      ChoicePills<String>(
        options: _cities,
        value: _city,
        label: (c) => c,
        onChanged: (c) => setState(() => _city = c),
      ),
      const SizedBox(height: 20),
      const FieldLabel('What you make'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final k in _kinds)
            PillChip(
              label: k,
              bold: true,
              on: _makes.contains(k),
              onTap: () => setState(
                () => _makes.contains(k) ? _makes.remove(k) : _makes.add(k),
              ),
            ),
        ],
      ),
    ],
  );

  Widget _aboutStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const FieldLabel('In two lines'),
      AppField(
        controller: _about,
        maxLines: 3,
        minLines: 3,
        maxLength: 160,
        hint: 'e.g. Telugu features and streaming series since 2014.',
      ),
      const SizedBox(height: 12),
      const FieldLabel('Website or Instagram', optional: true),
      AppField(
        controller: _link,
        keyboardType: TextInputType.url,
        textCapitalization: TextCapitalization.none,
      ),
    ],
  );

  Widget _verify(String name) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Art and Artist checks every production house before it can post public roles or issue credits. It protects people from fake productions and keeps credits trustworthy.',
        style: TextStyle(fontSize: 16, height: 1.45, color: AppColors.text2),
      ),
      const SizedBox(height: 18),
      InkWell(
        onTap: () async {
          final m = await pickPhoto(context, title: 'Add a document');
          if (m != null && mounted) setState(() => _document = m);
        },
        borderRadius: BorderRadius.circular(AppRadii.l),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.l),
            border: Border.all(color: AppColors.fillStrong, width: 1.5),
            color: _document != null ? AppColors.actionTint : null,
          ),
          child: Row(
            children: [
              Icon(
                _document != null
                    ? LucideIcons.fileCheck
                    : LucideIcons.fileText,
                size: 22,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _document != null ? 'Document added' : 'Add a document',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Registration, GST certificate, or a link to an official listing',
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.35,
                        color: AppColors.text2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      FieldLabel('Your role at $name'),
      AppField(controller: _role, hint: 'e.g. Producer, Founder'),
      const SizedBox(height: 16),
      InkWell(
        onTap: () => setState(() => _authorised = !_authorised),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: _authorised,
              activeColor: AppColors.action,
              onChanged: (v) => setState(() => _authorised = v ?? false),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  "I'm authorised to set up $name on Art and Artist and act for it",
                  style: const TextStyle(fontSize: 16, height: 1.4),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  void _submit() {
    final id = createHouse(
      ref,
      name: _name.text.trim(),
      city: _city!,
      about: _about.text.trim(),
      role: _role.text.trim(),
      makes: [..._makes],
      website: _link.text.trim(),
      document: _document,
    );
    setState(() => _created = id);
  }
}

/// The people at a house (`houseList`).
class HouseMembersScreen extends ConsumerWidget {
  const HouseMembersScreen(this.orgId, {super.key});

  final String orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final house = c.org(orgId);
    final me = ref
        .watch(membershipsProvider)
        .where((m) => m.orgId == orgId)
        .firstOrNull;
    final team = houseTeams[orgId] ?? const [];
    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16, top: 4),
            child: Text(
              house.name,
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.34,
              ),
            ),
          ),
          Group(
            title: 'Team',
            note:
                'Everyone here can act for ${house.name}. Only people marked "Can issue credits" can credit others.',
            children: [
              if (me != null)
                GroupRow(
                  leading: PartyAvatar(c.viewer.id, size: 36),
                  label: '${c.viewer.name} (you)',
                  detail:
                      '${me.role}${me.canIssueCredits ? ' · Can issue credits' : ''}',
                ),
              for (final (id, role) in team)
                GroupRow(
                  leading: PartyAvatar(id, size: 36),
                  label: c.person(id).name,
                  detail: role,
                ),
            ],
          ),
          const SizedBox(height: 16),
          AppButton(
            'Invite someone',
            icon: LucideIcons.userPlus,
            variant: ButtonVariant.outline,
            onTap: () => showToast(
              context,
              'Invites are sent once the account service is connected',
            ),
          ),
          const SizedBox(height: 28),
          if (me != null)
            AppButton(
              'Leave ${house.name}',
              variant: ButtonVariant.danger,
              onTap: () {
                ref.read(actingProvider.notifier).set('self');
                ref.read(membershipsProvider.notifier).leave(orgId);
                context.pop();
                showToast(context, 'You left ${house.name}');
              },
            ),
        ],
      ),
    );
  }
}

/// The houses the viewer belongs to (Settings → Your houses).
class HouseListScreen extends ConsumerWidget {
  const HouseListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final houses = ref.watch(membershipsProvider);
    final pending = ref.watch(pendingHousesProvider);
    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16, top: 4),
            child: Text(
              'Your houses',
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.34,
              ),
            ),
          ),
          if (houses.isEmpty)
            Text(
              "You're not part of a production house yet.",
              style: TextStyle(fontSize: 15, color: AppColors.text2),
            )
          else
            Group(
              children: [
                for (final m in houses)
                  GroupRow(
                    leading: OrgMark(c.org(m.orgId).initials, size: 36),
                    label: c.org(m.orgId).name,
                    value: pending.contains(m.orgId)
                        ? 'Verification pending'
                        : 'Member',
                    onTap: () => context.push(HousePaths.members(m.orgId)),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          AppButton(
            'Set up a production house',
            icon: LucideIcons.plus,
            variant: ButtonVariant.outline,
            onTap: () => context.push(HousePaths.setup),
          ),
        ],
      ),
    );
  }
}
