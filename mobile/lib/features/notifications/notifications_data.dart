import '../../data/sync.dart';
import '../../data/personal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/house.dart';
import '../../data/sample_data.dart';

/// Where a notification leads when tapped.
enum NoteTarget {
  profile,
  conversation,
  interest,
  project,
  person,
  houseProject,

  /// A house's invitation to join its team (targetId: the invitation).
  houseInvite,

  /// A new post by someone the person follows (targetId: the post).
  post,
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.actorId,
    required this.actor,
    required this.text,
    required this.time,
    required this.target,
    this.targetId,
    this.detail,
    this.toReview = false,
    this.network = false,
    this.forId,
  });

  /// The house this is for; null when it is for the person.
  final String? forId;

  final String id;
  final String actorId;

  /// Bold lead-in ("Blue Lotus Originals").
  final String actor;
  final String text;
  final String? detail;
  final String time;
  final bool toReview;

  /// Activity from people the viewer follows, shown in a quieter list.
  final bool network;
  final NoteTarget target;
  final String? targetId;
}

const _kiranNotes = [
  AppNotification(
    id: 'n-credit',
    actorId: 'bluelotus',
    actor: 'Blue Lotus Originals',
    text: ' issued you a credit on Fault Lines · S1.',
    time: '8m',
    toReview: true,
    target: NoteTarget.profile,
  ),
  AppNotification(
    id: 'n-konark',
    actorId: 'konark',
    actor: 'Konark Pictures',
    text: ' replied about Director of Photography',
    time: '12m',
    target: NoteTarget.conversation,
    targetId: 'c-konark',
  ),
  AppNotification(
    id: 'n-interest',
    actorId: 'nikhil',
    actor: '',
    text: '3 people are interested in your 1st AC collaboration',
    time: '2h',
    toReview: true,
    target: NoteTarget.interest,
  ),
  AppNotification(
    id: 'n-tidewater',
    actorId: 'tidewater',
    actor: '',
    text: 'Your credit from Tidewater Films is public:',
    detail: 'Additional Camera, Monsoon Letters',
    time: '1d',
    target: NoteTarget.project,
    targetId: 'monsoon',
  ),
  AppNotification(
    id: 'n-zoya',
    actorId: 'zoya',
    actor: 'Zoya Khan',
    text: ' followed you',
    time: '2d',
    target: NoteTarget.person,
    targetId: 'zoya',
  ),
  AppNotification(
    id: 'w-meera',
    actorId: 'meera',
    actor: 'Meera Krishnan',
    text: ' was credited on Monsoon Letters',
    time: '2h',
    network: true,
    target: NoteTarget.project,
    targetId: 'monsoon',
  ),
  AppNotification(
    id: 'w-sana',
    actorId: 'sana',
    actor: 'Sana Mirza',
    text: ' and 3 others were credited on Fault Lines · Season 1',
    time: '5h',
    network: true,
    target: NoteTarget.project,
    targetId: 'faultlines',
  ),
  AppNotification(
    id: 'w-nandini',
    actorId: 'nandini',
    actor: 'Nandini Rao',
    text: ' added the project Kaaval',
    time: '9h',
    network: true,
    target: NoteTarget.project,
    targetId: 'kaaval',
  ),
  AppNotification(
    id: 'w-arjun',
    actorId: 'arjun',
    actor: 'Arjun Rao',
    text: ' is looking for a gaffer in Mumbai',
    time: '4h',
    network: true,
    target: NoteTarget.person,
    targetId: 'arjun',
  ),
  AppNotification(
    id: 'w-rhea',
    actorId: 'rhea',
    actor: 'Rhea Kapoor',
    text: ' is open to work from 5 Oct',
    time: '1d',
    network: true,
    target: NoteTarget.person,
    targetId: 'rhea',
  ),
];

/// Tara's (`Fm.tara`): Saffron asked her to audition.
const _taraNotes = [
  AppNotification(
    id: 'tn1',
    actorId: 'saffron',
    actor: 'Saffron Reel Studios',
    text: ' invited you to audition for Paper Boats',
    time: '1h',
    target: NoteTarget.conversation,
    targetId: 'c-saffron',
  ),
];

/// For the houses someone acts for (`wn-seed`).
const _houseNotes = [
  AppNotification(
    id: 'wn-seed-1',
    forId: 'konark',
    actorId: 'vikram',
    actor: '',
    text:
        'Vikram Sen and 2 others are interested in Director of Photography on Neela Akasham',
    time: '1h',
    toReview: true,
    target: NoteTarget.houseProject,
    targetId: 'neela',
  ),
  AppNotification(
    id: 'wn-seed-2',
    forId: 'konark',
    actorId: 'sameer',
    actor: '',
    text:
        'Sameer Ali asked to correct a credit on Neeli Raat: Chief Lighting Technician, not Gaffer',
    time: '3h',
    toReview: true,
    target: NoteTarget.houseProject,
    targetId: 'neeliraat',
  ),
  AppNotification(
    id: 'wn-seed-3',
    forId: 'konark',
    actorId: 'meera',
    actor: '',
    text: 'Monsoon Letters: all 6 credits are now public',
    time: '2d',
    target: NoteTarget.project,
    targetId: 'monsoon',
  ),
];

/// The person's own, then those for houses they act for (`zu`).
final notificationsProvider = Provider<List<AppNotification>>((ref) {
  if (ref.watch(personalProvider) case final p?) return p.notifications;
  final houses = {for (final m in ref.watch(membershipsProvider)) m.orgId};
  return [
    ...switch (Sample.viewerId) {
      'kiran' => _kiranNotes,
      'tara' => _taraNotes,
      _ => const <AppNotification>[],
    },
    for (final n in _houseNotes)
      if (houses.contains(n.forId)) n,
  ];
});

/// Ids of notifications still unread; the first three start unread.
class UnreadNotifications extends Notifier<Set<String>> {
  @override
  Set<String> build() =>
      ref.watch(personalProvider)?.unreadNotifications ??
      {'n-credit', 'n-konark', 'n-interest', 'tn1', 'wn-seed-1', 'wn-seed-2'};

  void read(String id) {
    if (!state.contains(id)) return;
    state = {...state}..remove(id);
    ref.read(dbSyncProvider).readNotifications(id);
  }

  void readAll() {
    if (state.isEmpty) return;
    state = const {};
    ref.read(dbSyncProvider).readNotifications();
  }
}

final unreadIdsProvider = NotifierProvider<UnreadNotifications, Set<String>>(
  UnreadNotifications.new,
);

final unreadNotificationsProvider = Provider<int>((ref) {
  final unread = ref.watch(unreadIdsProvider);
  return ref
      .watch(notificationsProvider)
      .where((n) => unread.contains(n.id))
      .length;
});
