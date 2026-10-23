import 'personal.dart';
import 'sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'house.dart';
import 'models.dart';
import 'sample_data.dart';

enum EventRequestStatus { pending, confirmed, notAccommodated, withdrawn }

/// A request for a place at an event. The email goes only to the organiser.
class EventRequest {
  const EventRequest({
    required this.id,
    required this.eventId,
    required this.personId,
    required this.email,
    this.note = '',
    this.status = EventRequestStatus.pending,
  });

  final String id;
  final String eventId;
  final String personId;
  final String email;
  final String note;
  final EventRequestStatus status;

  EventRequest withStatus(EventRequestStatus s) => EventRequest(
    id: id,
    eventId: eventId,
    personId: personId,
    email: email,
    note: note,
    status: s,
  );
}

/// Every request on every event, the viewer's own included. Seeded with
/// the two the prototype gives a house to review.
class EventRequests extends Notifier<List<EventRequest>> {
  @override
  List<EventRequest> build() =>
      ref.watch(personalProvider)?.eventRequests ??
      const [
        EventRequest(
          id: 'er-sameer',
          eventId: 'ev-konark-crew',
          personId: 'sameer',
          email: 'sameer.event@example.com',
          note:
              'I would love to meet the camera and lighting team before the Araku shoot.',
        ),
        EventRequest(
          id: 'er-sana',
          eventId: 'ev-konark-crew',
          personId: 'sana',
          email: 'sana.event@example.com',
          note:
              'Interested in the camera-team discussion and meeting other assistants.',
        ),
      ];

  void request(String eventId, String email, String note) {
    final id = 'er-${Sample.viewerId}-$eventId';
    state = [
      for (final r in state)
        if (r.id != id) r,
      EventRequest(
        id: id,
        eventId: eventId,
        personId: Sample.viewerId,
        email: email,
        note: note,
      ),
    ];
    ref.read(dbSyncProvider).requestPlace(eventId, email, note);
  }

  void withdraw(String eventId) {
    _update(
      (r) => r.eventId == eventId && r.personId == Sample.viewerId,
      EventRequestStatus.withdrawn,
    );
    ref.read(dbSyncProvider).withdrawRequest(eventId);
  }

  void accept(String requestId) {
    _update((r) => r.id == requestId, EventRequestStatus.confirmed);
    ref.read(dbSyncProvider).confirmRequest(requestId);
  }

  /// Closing tells everyone still pending that a place couldn't be offered.
  void closePending(String eventId) {
    _update(
      (r) => r.eventId == eventId && r.status == EventRequestStatus.pending,
      EventRequestStatus.notAccommodated,
    );
    ref.read(dbSyncProvider).closePendingRequests(eventId);
  }

  void _update(bool Function(EventRequest) where, EventRequestStatus s) =>
      state = [for (final r in state) where(r) ? r.withStatus(s) : r];
}

final eventRequestsProvider =
    NotifierProvider<EventRequests, List<EventRequest>>(EventRequests.new);

/// The viewer's own request on [eventId], if any.
EventRequest? myEventRequest(List<EventRequest> all, String eventId) => all
    .where((r) => r.eventId == eventId && r.personId == Sample.viewerId)
    .firstOrNull;

/// Organiser edits, closes and cancellations, by event id; the catalog
/// shows these in place of the originals.
class EventEdits extends Notifier<Map<String, AppEvent>> {
  @override
  Map<String, AppEvent> build() => const {};

  void set(AppEvent e) {
    state = {...state, e.id: e};
    ref.read(dbSyncProvider).updateEvent(e);
  }
}

final eventEditsProvider = NotifierProvider<EventEdits, Map<String, AppEvent>>(
  EventEdits.new,
);

/// Where an event stands, as its banner says (`Hm`).
enum EventStatus { upcoming, today, full, closed, ended, cancelled }

EventStatus eventStatus(AppEvent e, List<EventRequest> requests) {
  final now = DateTime.now();
  if (e.cancelled) return EventStatus.cancelled;
  if ((e.end ?? e.start.add(const Duration(hours: 3))).isBefore(now)) {
    return EventStatus.ended;
  }
  if (e.closed) return EventStatus.closed;
  if (e.capacity != null && confirmedCount(e.id, requests) >= e.capacity!) {
    return EventStatus.full;
  }
  final today =
      now.year == e.start.year &&
      now.month == e.start.month &&
      now.day == e.start.day;
  return today ? EventStatus.today : EventStatus.upcoming;
}

int confirmedCount(String eventId, List<EventRequest> requests) => requests
    .where(
      (r) => r.eventId == eventId && r.status == EventRequestStatus.confirmed,
    )
    .length;

/// Who the viewer acts as right now, as a party id.
String actingParty(String acting) =>
    acting == 'self' ? Sample.viewerId : acting;

/// The viewer manages an event when acting as its host.
bool canManageEvent(String acting, AppEvent e) =>
    actingParty(acting) == e.hostId;

/// The event belongs to the viewer or one of their houses, but they are
/// acting as someone else ("Switch to organiser").
bool ownsEventElsewhere(
  String acting,
  List<Membership> memberships,
  AppEvent e,
) =>
    !canManageEvent(acting, e) &&
    (e.hostId == Sample.viewerId ||
        memberships.any((m) => m.orgId == e.hostId));
