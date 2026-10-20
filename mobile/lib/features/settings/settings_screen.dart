import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/config/env.dart';
import '../../core/router/routes.dart';
import '../../core/theme/appearance.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../entry/entry_state.dart';
import '../house/house_routes.dart';
import '../inbox/inbox_data.dart';
import '../profile/profile_data.dart';
import '../shared/report_sheet.dart';
import 'legal.dart';

/// On-device preferences. They move to the account once settings sync.
class Prefs {
  const Prefs({
    this.toggles = const {
      'n-credits': true,
      'n-messages': true,
      'n-interest': true,
      'n-matches': false,
      'p-search': true,
      'p-available': true,
      'twoStep': true,
    },
    this.whoCanMessage = 'Everyone',
    this.appearance = 'System',
  });

  final Map<String, bool> toggles;
  final String whoCanMessage;
  final String appearance;

  bool on(String k) => toggles[k] ?? false;

  Prefs copyWith({
    Map<String, bool>? toggles,
    String? whoCanMessage,
    String? appearance,
  }) => Prefs(
    toggles: toggles ?? this.toggles,
    whoCanMessage: whoCanMessage ?? this.whoCanMessage,
    appearance: appearance ?? this.appearance,
  );
}

class _PrefsNotifier extends Notifier<Prefs> {
  @override
  Prefs build() => const Prefs();

  void toggle(String k) =>
      state = state.copyWith(toggles: {...state.toggles, k: !state.on(k)});
  void set(Prefs p) => state = p;
}

final prefsProvider = NotifierProvider<_PrefsNotifier, Prefs>(
  _PrefsNotifier.new,
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({this.page, super.key});

  final String? page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (title, body) = switch (page) {
      'account' => ('Account', _account(context, ref)),
      'notifications' => ('Notifications', _notifications(ref)),
      'privacy' => ('Privacy and safety', _privacy(context, ref)),
      'appearance' => ('Appearance', _appearance(context, ref)),
      'help' => ('Help and support', _help(context)),
      'about' => ('About Art and Artist', _about(context)),
      'blocked' => ('Blocked accounts', _blocked(ref)),
      'data' => ('Your data', _data(context)),
      _ => ('Settings', _root(context, ref)),
    };

    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          LargeTitle(title),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: body,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _icon(IconData i) => Container(
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      color: AppColors.fill,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Icon(i, size: 18, color: AppColors.text),
  );

  static Widget _row(
    String label, {
    IconData? icon,
    String? value,
    String? detail,
    VoidCallback? onTap,
    bool danger = false,
  }) => GroupRow(
    inset: 0,
    leading: icon == null ? null : _icon(icon),
    label: label,
    value: value,
    detail: detail,
    danger: danger,
    onTap: onTap,
  );

  static Widget _gap() => const SizedBox(height: 24);

  List<Widget> _root(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    void go(String p) => context.push(Paths.settings(p));
    return [
      Group(
        flat: true,
        title: 'Account',
        children: [
          _row('Account', icon: LucideIcons.user, onTap: () => go('account')),
          _row(
            'Your houses',
            icon: LucideIcons.building2,
            value: '${ref.watch(membershipsProvider).length}',
            onTap: () => context.push(HousePaths.houses),
          ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        title: 'Preferences',
        children: [
          _row(
            'Appearance',
            icon: LucideIcons.palette,
            value: appearance,
            onTap: () => go('appearance'),
          ),
          _row(
            'Notifications',
            icon: LucideIcons.bell,
            onTap: () => go('notifications'),
          ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        title: 'Privacy and safety',
        children: [
          _row(
            'Privacy and safety',
            icon: LucideIcons.shield,
            onTap: () => go('privacy'),
          ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        title: 'Support',
        children: [
          _row(
            'Help and support',
            icon: LucideIcons.circleQuestionMark,
            onTap: () => go('help'),
          ),
          _row(
            'About Art and Artist',
            icon: LucideIcons.info,
            onTap: () => go('about'),
          ),
        ],
      ),
      const SizedBox(height: 36),
      Align(
        alignment: Alignment.centerLeft,
        child: GestureDetector(
          onTap: () => _signOut(context, ref),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Sign out', style: TextStyle(fontSize: 17)),
          ),
        ),
      ),
    ];
  }

  void _signOut(BuildContext context, WidgetRef ref) {
    showAppSheet<void>(
      context,
      title: 'Sign out?',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your drafts on this device are kept. Sign in again to pick up where you left off.',
            style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
          ),
          const SizedBox(height: 20),
          AppButton(
            'Sign out',
            size: ButtonSize.l,
            variant: ButtonVariant.danger,
            onTap: () async {
              Navigator.pop(sheet);
              if (Env.clerkConfigured) {
                await ClerkAuth.of(context, listen: false).signOut();
              } else if (context.mounted) {
                // Sample mode: back to the welcome screen.
                context.go('/home');
                ref.read(onboardedProvider.notifier).reset();
              }
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _account(BuildContext context, WidgetRef ref) {
    final name = ref
        .watch(profilePersonProvider(ref.watch(catalogProvider).viewer.id))
        .name;
    final twoStep = ref.watch(prefsProvider).on('twoStep');
    void note(String t) => showToast(context, t);
    return [
      Group(
        flat: true,
        title: 'Account',
        children: [
          _row(
            'Name',
            value: name,
            onTap: () => context.push(Paths.editProfile),
          ),
          _row(
            'Phone',
            value: '+91 98••• ••210',
            onTap: () => note('Phone is verified'),
          ),
          _row(
            'Email',
            value: 'kiran@••••.in',
            onTap: () => note('Email is verified'),
          ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        title: 'Ways to sign in',
        note:
            'Art and Artist never links sign-in methods on its own. Connecting one asks you to sign in with it once.',
        children: [
          for (final m in ['Apple', 'Google', 'Email'])
            _row(m, value: 'Connected', onTap: () => note('$m is connected')),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        title: 'Security',
        children: [
          GroupRow(
            inset: 0,
            label: 'Two-step verification',
            chevron: false,
            trailing: Switch(
              value: twoStep,
              activeTrackColor: AppColors.available,
              activeThumbColor: Colors.white,
              onChanged: (_) =>
                  ref.read(prefsProvider.notifier).toggle('twoStep'),
            ),
          ),
          _row(
            'Signed-in devices',
            value: '2',
            onTap: () => showAppSheet<void>(
              context,
              title: 'Signed-in devices',
              builder: (_) => const Group(
                children: [
                  GroupRow(label: 'This phone', detail: 'Android · Active now'),
                  GroupRow(
                    label: 'Chrome on Windows',
                    detail: 'Hyderabad · 2 days ago',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        title: 'Your data',
        children: [
          _row(
            'Agreements and download',
            onTap: () => context.push(Paths.settings('data')),
          ),
          _row('Delete account', danger: true, onTap: () => _delete(context)),
        ],
      ),
    ];
  }

  void _delete(BuildContext context) {
    showAppSheet<void>(
      context,
      title: 'Delete account?',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your profile, work and messages are removed after 30 days. Credits you accepted stay on their projects without your name. You can cancel by signing in before then.',
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: AppColors.text2,
            ),
          ),
          const SizedBox(height: 20),
          AppButton(
            'Delete account',
            size: ButtonSize.l,
            variant: ButtonVariant.solidDanger,
            onTap: () {
              Navigator.pop(sheet);
              showToast(
                context,
                'Deletion needs the account service, which is not connected yet',
              );
            },
          ),
          const SizedBox(height: 10),
          AppButton(
            'Keep my account',
            size: ButtonSize.l,
            variant: ButtonVariant.outline,
            onTap: () => Navigator.pop(sheet),
          ),
        ],
      ),
    );
  }

  List<Widget> _notifications(WidgetRef ref) {
    final p = ref.watch(prefsProvider);
    Widget sw(String k, String label, String detail) => SwitchRow(
      grouped: true,
      label: label,
      detail: detail,
      value: p.on(k),
      onChanged: (_) => ref.read(prefsProvider.notifier).toggle(k),
    );
    return [
      Group(
        children: [
          sw(
            'n-credits',
            'Credits',
            'A production credits you, or answers a correction',
          ),
          sw('n-messages', 'Messages', 'New messages and replies'),
          sw(
            'n-interest',
            'Interest in your collaborations',
            'Someone shows interest in a role you posted',
          ),
          sw(
            'n-matches',
            'Roles that match you',
            'New roles for your craft and city',
          ),
        ],
      ),
    ];
  }

  List<Widget> _privacy(BuildContext context, WidgetRef ref) {
    final p = ref.watch(prefsProvider);
    final blocked = ref.watch(blockedProvider);
    Widget sw(String k, String label, String detail) => SwitchRow(
      grouped: true,
      label: label,
      detail: detail,
      value: p.on(k),
      onChanged: (_) => ref.read(prefsProvider.notifier).toggle(k),
    );
    return [
      Group(
        title: 'Visibility',
        note: "Credits you've accepted are always public on their project.",
        children: [
          sw(
            'p-search',
            'Show me in search',
            'People and productions can find your profile',
          ),
          sw(
            'p-available',
            "Show when I'm available",
            'On your profile and in role matching',
          ),
        ],
      ),
      _gap(),
      Group(
        title: 'Messages',
        children: [
          GroupRow(
            label: 'Who can message me',
            value: p.whoCanMessage,
            onTap: () => showAppSheet<void>(
              context,
              title: 'Who can message me',
              builder: (sheet) => Group(
                children: [
                  for (final o in [
                    'Everyone',
                    'People I follow',
                    'Productions only',
                  ])
                    GroupRow(
                      label: o,
                      selected: o == p.whoCanMessage,
                      onTap: () {
                        ref
                            .read(prefsProvider.notifier)
                            .set(p.copyWith(whoCanMessage: o));
                        Navigator.pop(sheet);
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      _gap(),
      Group(
        title: 'Safety',
        children: [
          GroupRow(
            label: 'Blocked accounts',
            value: blocked.isEmpty ? 'None' : '${blocked.length}',
            onTap: () => context.push(Paths.settings('blocked')),
          ),
          GroupRow(
            label: 'How blocking works',
            onTap: () => openLegal(context, LegalDoc.blocking),
          ),
          GroupRow(
            label: 'How reporting works',
            onTap: () => openLegal(context, LegalDoc.reporting),
          ),
        ],
      ),
    ];
  }

  List<Widget> _blocked(WidgetRef ref) {
    final blocked = ref.watch(blockedProvider);
    final c = ref.watch(catalogProvider);
    if (blocked.isEmpty) {
      return [
        Text(
          "You haven't blocked anyone. Block from a profile's More menu.",
          style: TextStyle(fontSize: 15, color: AppColors.text2),
        ),
      ];
    }
    return [
      Group(
        children: [
          for (final id in blocked)
            GroupRow(
              leading: PartyAvatar(id, size: 36),
              label: c.ownerName(id),
              trailing: AppButton(
                'Unblock',
                size: ButtonSize.s,
                variant: ButtonVariant.outline,
                onTap: () => ref.read(blockedProvider.notifier).unblock(id),
              ),
            ),
        ],
      ),
    ];
  }

  List<Widget> _appearance(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appearanceProvider);
    void pick(String v) => ref.read(appearanceProvider.notifier).set(v);
    return [
      Group(
        children: [
          for (final (v, d) in const [
            ('System', 'Follow device appearance'),
            ('Light', 'Always use light mode'),
            ('Dark', 'Always use dark mode'),
          ])
            GroupRow(
              label: v,
              detail: d,
              selected: mode == v,
              onTap: () => pick(v),
            ),
        ],
      ),
    ];
  }

  List<Widget> _help(BuildContext context) => [
    Group(
      children: [
        GroupRow(
          label: 'Contact support',
          detail: 'support@artandartist.film',
          onTap: () {
            Clipboard.setData(
              const ClipboardData(text: 'support@artandartist.film'),
            );
            showToast(context, 'Support email copied');
          },
        ),
        GroupRow(
          label: 'Report a problem',
          onTap: () => showReportSheet(context, subject: 'the app'),
        ),
        GroupRow(
          label: 'Community guidelines',
          onTap: () => openLegal(context, LegalDoc.guidelines),
        ),
      ],
    ),
  ];

  List<Widget> _about(BuildContext context) => [
    Group(
      children: [
        GroupRow(
          label: 'Terms of Service',
          onTap: () => openLegal(context, LegalDoc.terms),
        ),
        GroupRow(
          label: 'Privacy Policy',
          onTap: () => openLegal(context, LegalDoc.privacy),
        ),
        const GroupRow(label: 'Version', value: '0.1.0 (sample data)'),
      ],
    ),
  ];

  List<Widget> _data(BuildContext context) => [
    Group(
      title: 'Agreements',
      children: [
        GroupRow(
          label: 'Terms of Service',
          detail: 'Accepted 18 Oct',
          onTap: () => openLegal(context, LegalDoc.terms),
        ),
        GroupRow(
          label: 'Privacy Policy',
          detail: 'Accepted 18 Oct',
          onTap: () => openLegal(context, LegalDoc.privacy),
        ),
      ],
    ),
    _gap(),
    Group(
      title: 'Download',
      note:
          'A copy of your profile, credits, messages and reviews, sent to your email as a zip.',
      children: [
        GroupRow(
          icon: LucideIcons.download,
          label: 'Request a copy of your data',
          onTap: () =>
              showToast(context, "Requested. We'll email you within 48 hours."),
        ),
      ],
    ),
  ];
}
