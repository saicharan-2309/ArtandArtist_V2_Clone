import 'package:flutter/foundation.dart' show kIsWeb;
import '../../data/personal.dart';
import '../../data/sync.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../data/e2e/keys.dart';
import '../../data/push.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/clerk_session.dart';
import '../../core/config/env.dart';
import '../../core/router/routes.dart';
import '../../core/theme/appearance.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/stars.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../entry/entry_state.dart';
import '../inbox/inbox_data.dart';
import '../profile/profile_data.dart';
import '../house/identity_sheet.dart';
import 'account_live.dart';
import 'moderation_screen.dart';
import 'legal.dart';
import 'settings_account.dart';
import '../../core/widgets/key_tap.dart';

/// The person's settings. Signed in, they're loaded from and saved to the
/// database (person_settings, and house_member_settings per house).
class Prefs {
  const Prefs({
    this.toggles = const {
      'n-credits': true,
      'n-messages': true,
      'n-interest': true,
      'n-matches': false,
      'n-follows': true,
      'n-posts': true,
      'n-events': true,
      'n-projects': true,
      'p-search': true,
      'p-web': true,
      'p-online': true,
      'e-messages': true,
      'e-activity': true,
      'e-news': false,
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
  /// Switches and the person_settings column each is.
  static const _columns = {
    'n-credits': 'notify_credits',
    'n-messages': 'notify_messages',
    'n-interest': 'notify_interest',
    'n-matches': 'notify_matches',
    'n-follows': 'notify_follows',
    'n-posts': 'notify_posts',
    'n-events': 'notify_events',
    'n-projects': 'notify_projects',
    'p-search': 'show_in_search',
    'p-web': 'search_engines',
    'p-online': 'show_online',
    'e-messages': 'email_messages',
    'e-activity': 'email_activity',
    'e-news': 'product_emails',
    'twoStep': 'two_step',
  };

  /// House switches (`h-<house>-<kind>`) and their columns.
  static const _houseColumns = {
    'interest': 'notify_interest',
    'corrections': 'notify_corrections',
    'messages': 'notify_messages',
  };

  static const _who = {
    'Everyone': 'everyone',
    'People I follow': 'following',
    'Productions only': 'productions',
  };

  @override
  Prefs build() {
    final p = ref.watch(personalProvider);
    if (p == null) return const Prefs();
    const d = Prefs();
    return Prefs(
      toggles: {
        ...d.toggles,
        for (final MapEntry(:key, :value) in _columns.entries)
          if (p.settings[value] case final bool on) key: on,
        for (final MapEntry(key: house, value: row) in p.houseSettings.entries)
          for (final MapEntry(:key, :value) in _houseColumns.entries)
            if (row[value] case final bool on) 'h-$house-$key': on,
      },
      whoCanMessage:
          _who.entries
              .where((e) => e.value == p.settings['who_can_message'])
              .firstOrNull
              ?.key ??
          d.whoCanMessage,
      appearance: d.appearance,
    );
  }

  void toggle(String k) {
    final on = !state.on(k);
    state = state.copyWith(toggles: {...state.toggles, k: on});
    final sync = ref.read(dbSyncProvider);
    if (_columns[k] case final column?) {
      sync.saveSettings({column: on});
    } else if (RegExp(r'^h-(.+)-(\w+)$').firstMatch(k) case final m?) {
      if (_houseColumns[m.group(2)] case final column?) {
        sync.saveHouseSettings(m.group(1)!, {column: on});
      }
    }
  }

  void set(Prefs p) {
    final who = p.whoCanMessage != state.whoCanMessage;
    state = p;
    if (who) {
      ref.read(dbSyncProvider).saveSettings({
        'who_can_message': _who[p.whoCanMessage] ?? 'everyone',
      });
    }
  }
}

final prefsProvider = NotifierProvider<_PrefsNotifier, Prefs>(
  _PrefsNotifier.new,
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({this.page, super.key});

  final String? page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (page == 'data' || page == 'delete') {
      return YourDataPage(startAtDelete: page == 'delete');
    }
    final acting = ref.watch(actingProvider);
    final (title, body) = switch (page) {
      'houses' => ('Houses you act for', _houses(context, ref)),
      'account' => ('Account', _account(context, ref)),
      'notifications' => ('Notifications', _notifications(ref)),
      'privacy' => ('Privacy and safety', _privacy(context, ref)),
      'appearance' => ('Appearance', _appearance(context, ref)),
      'help' => ('Help and support', _help(context)),
      'about' => ('About Art and Artist', _about(context, ref)),
      'blocked' => ('Blocked accounts', _blocked(ref)),
      _ when acting != 'self' => (
        'House settings',
        _house(context, ref, acting),
      ),
      _ => ('Settings', _root(context, ref)),
    };

    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          LargeTitle(
            title,
            subtitle: page == null && acting != 'self'
                ? 'For ${ref.watch(catalogProvider).org(acting).name}. Your personal settings are on your own profile.'
                : null,
          ),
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
          if (ref.watch(membershipsProvider).isNotEmpty)
            _row(
              'Houses you act for',
              icon: LucideIcons.building2,
              value: '${ref.watch(membershipsProvider).length}',
              onTap: () => go('houses'),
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
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: TapDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => confirmSignOut(context, ref),
            child: const Padding(
              // 44 tall in all: Apple's minimum tap size.
              padding: EdgeInsets.symmetric(vertical: 11, horizontal: 4),
              child: Text('Sign out', style: TextStyle(fontSize: 17)),
            ),
          ),
        ),
      ),
    ];
  }

  /// The house's page, people, credit authority and notifications (`eO`).
  List<Widget> _house(BuildContext context, WidgetRef ref, String orgId) {
    final c = ref.watch(catalogProvider);
    final house = c.org(orgId);
    final pending = ref.watch(pendingHousesProvider).contains(orgId);
    final me = ref
        .watch(membershipsProvider)
        .where((m) => m.orgId == orgId)
        .firstOrNull;
    final viewer = c.viewer;
    // Who acts for the house (`Z7`), owner first.
    final team = ref.watch(houseTeamProvider(orgId)).value ?? const [];
    final people = [
      for (final t in team)
        (
          t.personId == viewer.id
              ? '${c.person(t.personId).name} (you)'
              : c.person(t.personId).name,
          t.owner ? 'Owner' : (t.title.isEmpty ? 'Member' : t.title),
          t.canIssueCredits,
        ),
    ];
    final ownerRow = team.where((t) => t.owner).firstOrNull;
    final owner = ownerRow == null ? null : c.person(ownerRow.personId).name;
    final iOwn = me?.owner == true || ownerRow?.personId == viewer.id;
    final p = ref.watch(prefsProvider);
    Widget sw(String k, String label, String? detail) => SwitchRow(
      grouped: true,
      inset: 0,
      label: label,
      detail: detail,
      value: p.toggles[k] ?? true,
      onChanged: (_) => ref
          .read(prefsProvider.notifier)
          .set(p.copyWith(toggles: {...p.toggles, k: !(p.toggles[k] ?? true)})),
    );
    return [
      Group(
        flat: true,
        outlined: true,
        title: 'Page',
        children: [
          GroupRow(
            inset: 0,
            leading: OrgMark(house.initials, logo: house.logo, size: 32),
            label: house.name,
            value: 'View',
            onTap: () => context.push(Paths.org(orgId)),
          ),
          GroupRow(
            inset: 0,
            label: 'Verification',
            value: pending ? 'Pending' : null,
            trailing: pending
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 8),
                      Text(
                        'Verified',
                        style: TextStyle(fontSize: 15, color: AppColors.text2),
                      ),
                      const SizedBox(width: 4),
                      const VerifiedBadge(size: 13),
                      const SizedBox(width: 6),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: AppColors.text3,
                      ),
                    ],
                  ),
            onTap: () => showAppSheet<void>(
              context,
              title: pending ? 'Verification pending' : 'Verified house',
              builder: (_) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pending
                        ? "Art and Artist is checking ${house.name}'s company documents. Until then the house can prepare privately: its page, private projects and members."
                        : "Art and Artist checked ${house.name}'s company documents. The house can publish roles, issue credits, share projects and appear in search.",
                    style: AppText.meta,
                  ),
                  if (pending) ...[
                    const SizedBox(height: 10),
                    Text(
                      "Public roles, credits, sharing and search unlock once it's verified. We'll tell you here and by email.",
                      style: AppText.meta,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        outlined: true,
        title: 'Who can act for this house',
        note:
            'Members can open roles, review interest and message as the house. Only the owner${owner == null ? '' : ', $owner,'} can add or remove people.',
        children: [
          for (final (name, role, _) in people)
            GroupRow(inset: 0, label: name, detail: role, chevron: false),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        outlined: true,
        title: 'Credit authority',
        note:
            "Credits on this house's projects are issued by the house, never by the person credited.",
        children: [
          GroupRow(
            inset: 0,
            label: 'Can issue credits',
            value: [
              for (final (name, _, can) in people)
                if (can) name.split(' ').first,
            ].join(', '),
            chevron: false,
          ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        outlined: true,
        title: 'House notifications',
        note: 'These go to everyone who acts for the house.',
        children: [
          sw('h-$orgId-interest', 'Interest in our roles', null),
          sw(
            'h-$orgId-corrections',
            'Credit corrections',
            'Someone asks to correct a credit we issued',
          ),
          sw('h-$orgId-messages', 'Messages to the house', null),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        outlined: true,
        title: 'This device',
        children: [
          _row(
            'Appearance',
            icon: LucideIcons.palette,
            value: ref.watch(appearanceProvider),
            onTap: () => context.push(Paths.settings('appearance')),
          ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        outlined: true,
        children: [
          if (iOwn)
            GroupRow(
              inset: 0,
              label: "You own ${house.name}, so you can't stop acting for it",
              chevron: false,
            )
          else
            GroupRow(
              inset: 0,
              label: 'Stop acting for ${house.name}',
              chevron: false,
              danger: true,
              onTap: () => showAppSheet<void>(
                context,
                title: 'Stop acting for ${house.name}?',
                builder: (sheet) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      "You'll no longer be able to open roles, review interest, message or issue credits as ${house.name}. Everything you did for the house stays with the house. Your own profile and credits don't change.",
                      style: AppText.meta,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'To act for it again, the owner has to add you.',
                      style: AppText.meta,
                    ),
                    const SizedBox(height: 16),
                    AppButton(
                      'Stop acting for ${house.name}',
                      size: ButtonSize.l,
                      variant: ButtonVariant.danger,
                      onTap: () {
                        ref.read(actingProvider.notifier).set('self');
                        ref.read(membershipsProvider.notifier).leave(orgId);
                        Navigator.pop(sheet);
                        context.pop();
                        showToast(
                          context,
                          'You no longer act for ${house.name}',
                        );
                      },
                    ),
                    AppButton(
                      'Cancel',
                      variant: ButtonVariant.plain,
                      onTap: () => Navigator.pop(sheet),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ];
  }

  /// Houses the viewer can act for; tapping one switches to it.
  List<Widget> _houses(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final pending = ref.watch(pendingHousesProvider);
    return [
      Group(
        note: "A house's owner decides who can act for it.",
        children: [
          for (final m in ref.watch(membershipsProvider))
            GroupRow(
              leading: OrgMark(
                c.org(m.orgId).initials,
                logo: c.org(m.orgId).logo,
                size: 32,
              ),
              label: c.org(m.orgId).name,
              value: pending.contains(m.orgId)
                  ? 'Verification pending'
                  : 'Member',
              onTap: () => switchActing(context, ref, m.orgId),
            ),
        ],
      ),
    ];
  }

  List<Widget> _account(BuildContext context, WidgetRef ref) {
    final name = ref
        .watch(profilePersonProvider(ref.watch(catalogProvider).viewer.id))
        .name;
    // Signed in for real: Clerk and the database are the truth.
    final clerk = Env.clerkConfigured ? ClerkAuth.of(context) : null;
    if (clerk != null && clerk.user != null) {
      return _liveAccount(context, ref, clerk, name);
    }
    final acct = ref.watch(accountProvider);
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
            value: acct.phone,
            onTap: () => showChangeContactSheet(context, phone: true),
          ),
          _row(
            'Email',
            value: acct.email,
            onTap: () => showChangeContactSheet(context, phone: false),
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
          for (final m in signInMethods)
            _row(
              m,
              value: acct.signIn.contains(m) ? 'Connected' : 'Connect',
              onTap: () => showSignInSheet(context, ref, m),
            ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        title: 'Security',
        children: [
          _row(
            'Signed-in devices',
            value: acct.othersSignedOut ? '1' : '2',
            onTap: () => showDevicesSheet(context, ref),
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
        ],
      ),
      _gap(),
      Group(
        flat: true,
        children: [
          _row(
            'Delete account',
            danger: true,
            onTap: () => context.push(Paths.settings('delete')),
          ),
        ],
      ),
    ];
  }

  List<Widget> _liveAccount(
    BuildContext context,
    WidgetRef ref,
    ClerkAuthState clerk,
    String name,
  ) {
    final user = clerk.user!;
    final phone = user.phoneNumbers
        ?.where((p) => p.isVerified)
        .map((p) => p.identifier)
        .firstOrNull;
    final email = user.email ?? ref.watch(personalProvider)?.email;
    final devices = ref.watch(devicesProvider).value;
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
          // Hidden until phone codes can be sent (an unfinished row is
          // turned down at review).
          if (phone != null || phoneTexts)
            _row(
              'Phone',
              value: phone != null ? prettyPhone(phone) : 'Add',
              onTap: () => showPhoneSheet(context, ref, clerk),
            ),
          _row(
            'Email',
            value: email ?? 'Add',
            onTap: () => showEmailSheet(context),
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
          _row(
            'Email code',
            value: email == null ? null : 'On',
            onTap: () => showAppSheet<void>(
              context,
              title: 'Email code',
              builder: (_) => Text(
                email == null
                    ? 'Add an email to sign in with a code.'
                    : 'You can always sign in with a code sent to $email. To use a different address, change your email above.',
                style: AppText.body,
              ),
            ),
          ),
          for (final m in const ['Google', 'Apple'])
            _row(
              m,
              value: connectedAccount(clerk, m) == null
                  ? 'Connect'
                  : 'Connected',
              onTap: () => showProviderSheet(context, clerk, m),
            ),
        ],
      ),
      _gap(),
      Group(
        flat: true,
        title: 'Security',
        children: [
          _row(
            'Signed-in devices',
            value: devices == null ? null : '${devices.length}',
            onTap: () => showRealDevicesSheet(context, clerk),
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
        ],
      ),
      _gap(),
      Group(
        flat: true,
        children: [
          _row(
            'Delete account',
            danger: true,
            onTap: () => context.push(Paths.settings('delete')),
          ),
        ],
      ),
    ];
  }

  List<Widget> _notifications(WidgetRef ref) {
    final p = ref.watch(prefsProvider);
    Widget sw(String k, String label, String? detail) => SwitchRow(
      grouped: true,
      label: label,
      detail: detail,
      value: p.on(k),
      onChanged: (_) => ref.read(prefsProvider.notifier).toggle(k),
    );
    return [
      Group(
        note: ref.watch(membershipsProvider).isNotEmpty
            ? 'Each house you act for has its own notification settings.'
            : null,
        children: [
          sw(
            'n-credits',
            'Credits',
            'A production credits you, or answers a correction',
          ),
          sw('n-messages', 'Messages', null),
          sw('n-interest', 'Interest in your collaborations', null),
          sw('n-matches', 'Roles that match you', null),
          sw('n-follows', 'New followers', 'Someone starts following you'),
          sw(
            'n-posts',
            'Posts from people you follow',
            'Including your connections',
          ),
          sw(
            'n-events',
            'Events from people you follow',
            'When someone you follow hosts an event',
          ),
          sw(
            'n-projects',
            'Projects from people you follow',
            'When someone you follow shares a project',
          ),
        ],
      ),
      _gap(),
      Group(
        title: 'Email',
        note:
            "Emails never include what's in your messages. Each email also "
            'has a link to turn it off.',
        children: [
          sw(
            'e-messages',
            'Unread messages',
            'When a message waits more than half an hour (at most twice a day)',
          ),
          sw(
            'e-activity',
            'Credits, interest and invitations',
            "When you haven't seen them in the app",
          ),
          sw(
            'e-news',
            'News from Art and Artist',
            'New features, now and then',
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
        note:
            "Credits you've accepted are always public on their project. "
            "Whether you're open to work shows on your profile; change it there.",
        children: [
          sw(
            'p-search',
            'Show me in search',
            'People and productions can find your profile',
          ),
          sw(
            'p-web',
            'Show my profile outside Art and Artist',
            'Your name, photo, craft and city on Google and in shared links',
          ),
          sw(
            'p-online',
            "Show when I'm online",
            "People you have a chat with see when you're in the app. "
                "Off, you can't see theirs either.",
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
          'No one blocked.',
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
            ('System', "Follows your phone's appearance setting."),
            ('Light', 'Always light, whatever your phone is set to.'),
            ('Dark', 'Always dark, whatever your phone is set to.'),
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
    // Moderators (see private.moderators) also get the Reports screen.
    Consumer(
      builder: (context, ref, _) => ref.watch(amModeratorProvider).value == true
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Group(
                  title: 'Moderation',
                  children: [
                    GroupRow(
                      label: 'Reports',
                      detail: 'What members reported, and your decisions',
                      onTap: () => context.push(Paths.moderation),
                    ),
                  ],
                ),
                _gap(),
              ],
            )
          : const SizedBox.shrink(),
    ),
    Group(
      children: [
        GroupRow(
          label: 'Contact support',
          detail: 'support@artonym.in',
          onTap: () {
            Clipboard.setData(const ClipboardData(text: 'support@artonym.in'));
            showToast(context, 'Support email copied');
          },
        ),
        GroupRow(
          label: 'Report a problem',
          onTap: () => showProblemSheet(context),
        ),
        GroupRow(
          label: 'Community guidelines',
          onTap: () => openLegal(context, LegalDoc.guidelines),
        ),
      ],
    ),
  ];

  List<Widget> _about(BuildContext context, WidgetRef ref) => [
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
        GroupRow(
          label: 'Version',
          value: switch (ref.watch(appVersionProvider).value) {
            final v? => Env.clerkConfigured ? v : '$v (sample data)',
            null => '',
          },
        ),
      ],
    ),
  ];
}

/// "0.1.0 (1)", from the installed app.
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return '${info.version} (${info.buildNumber})';
});

/// Asks before signing out (Settings, and the website's "Me" menu).
void confirmSignOut(BuildContext context, WidgetRef ref) {
  showAppSheet<void>(
    context,
    title: 'Sign out?',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          kIsWeb
              ? "You'll need to sign in again in this browser."
              : "You'll need to sign in again on this phone.",
          style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
        ),
        const SizedBox(height: 20),
        AppButton(
          'Sign out',
          size: ButtonSize.l,
          onTap: () async {
            Navigator.pop(sheet);
            if (!context.mounted) return;
            // Back to the welcome screen (the intro was seen already).
            final clerk = Env.clerkConfigured
                ? ClerkAuth.of(context, listen: false)
                : null;
            final router = GoRouter.of(context);
            final onboarded = ref.read(onboardedProvider.notifier);
            showToast(context, 'Signing out…');
            // Forgetting this phone for notifications needs the session, so
            // it goes first, but it never holds up signing out.
            await Push.forget();
            try {
              if (clerk != null) await ClerkSession.signOut(clerk);
            } catch (_) {
              if (context.mounted) {
                showToast(
                  context,
                  "Couldn't sign out. Check your connection and try again.",
                );
              }
              return;
            }
            // Signed out: the welcome screen shows; the next sign-in starts
            // at Home.
            MessageKeys.signOut();
            onboarded.reset();
            router.go('/home');
          },
        ),
        const SizedBox(height: 10),
        AppButton(
          'Cancel',
          size: ButtonSize.l,
          variant: ButtonVariant.secondary,
          onTap: () => Navigator.pop(sheet),
        ),
      ],
    ),
  );
}
