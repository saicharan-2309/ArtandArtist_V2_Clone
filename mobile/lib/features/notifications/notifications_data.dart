import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where a notification leads when tapped.
enum NoteTarget { profile, conversation, interest, project, person }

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
  });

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

const _notifications = [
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

final notificationsProvider = Provider<List<AppNotification>>(
  (ref) => _notifications,
);

/// Ids of notifications still unread; the first three start unread.
class UnreadNotifications extends Notifier<Set<String>> {
  @override
  Set<String> build() => {'n-credit', 'n-konark', 'n-interest'};

  void read(String id) => state = {...state}..remove(id);
  void readAll() => state = const {};
}

final unreadIdsProvider = NotifierProvider<UnreadNotifications, Set<String>>(
  UnreadNotifications.new,
);

final unreadNotificationsProvider = Provider<int>(
  (ref) => ref.watch(unreadIdsProvider).length,
);
