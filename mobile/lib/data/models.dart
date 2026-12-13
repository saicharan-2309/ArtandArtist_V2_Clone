import '../core/widgets/app_photo.dart';
import 'chat_media.dart';

/// Domain models for the film-crew network. Field names follow the web
/// prototype's sample data so the two stay easy to compare; they will be
/// mapped to Supabase tables when the backend is reshaped.

class Person {
  const Person({
    required this.id,
    required this.name,
    required this.role,
    required this.craft,
    required this.city,
    required this.years,
    this.languages = const [],
    this.verified = false,
    this.availableFrom,
    this.gear,
    this.isPrivate = false,
    this.openToWork = false,
    this.chosenPhoto,
    this.experience,
    this.openToTravel = false,
  });

  /// A photo the person picked on this device; replaces the sample one.
  final Media? chosenPhoto;

  final String id;
  final String name;
  final String role;
  final String craft;
  final String city;
  final int years;
  final List<String> languages;
  final bool verified;
  final String? availableFrom;
  final String? gear;
  final bool isPrivate;

  /// Open to work with no start date ([availableFrom] implies open too).
  final bool openToWork;

  /// Their experience as they gave it on their profile (`lt2`, `2-5`,
  /// `5-10`, `10+`; see experienceOptions), or null.
  final String? experience;

  /// Open to travel for work, from their profile.
  final bool openToTravel;

  bool get isAvailable => openToWork || availableFrom != null;

  Person copyWith({
    String? name,
    String? role,
    String? craft,
    String? city,
    List<String>? languages,
    String? availableFrom,
    bool clearAvailableFrom = false,
    bool? openToWork,
    Media? photo,
  }) => Person(
    chosenPhoto: photo ?? chosenPhoto,
    id: id,
    name: name ?? this.name,
    role: role ?? this.role,
    craft: craft ?? this.craft,
    city: city ?? this.city,
    years: years,
    languages: languages ?? this.languages,
    verified: verified,
    availableFrom: clearAvailableFrom
        ? null
        : availableFrom ?? this.availableFrom,
    gear: gear,
    isPrivate: isPrivate,
    openToWork: openToWork ?? this.openToWork,
    experience: experience,
    openToTravel: openToTravel,
  );

  static const _withPhotos = {
    'aditi',
    'anvi',
    'arjun',
    'dev',
    'devika',
    'farhan',
    'ishaan',
    'kabir',
    'kiran',
    'lakshmi',
    'meera',
    'nandini',
    'nikhil',
    'priya',
    'raghu',
    'rhea',
    'sameer',
    'sana',
    'tara',
    'teja',
    'vikram',
    'zoya',
  };

  Media? get photo =>
      chosenPhoto ?? (_withPhotos.contains(id) ? Media('people/$id') : null);

  String get initials => name.split(' ').take(2).map((w) => w[0]).join();
}

class Org {
  const Org({
    required this.id,
    required this.name,
    required this.city,
    required this.about,
    this.verified = true,
    this.logo,
    this.website = '',
  });

  final String id;
  final String name;
  final String city;
  final String about;
  final bool verified;

  /// The house's logo; its initials stand in until there is one.
  final Media? logo;
  final String website;

  Org copyWith({String? city, String? about, Media? logo, String? website}) =>
      Org(
        id: id,
        name: name,
        city: city ?? this.city,
        about: about ?? this.about,
        verified: verified,
        logo: logo ?? this.logo,
        website: website ?? this.website,
      );

  /// Two-letter monogram used where orgs have no logo (e.g. "KP").
  String get initials => name.split(' ').take(2).map((w) => w[0]).join();
}

class Credit {
  const Credit(this.personId, this.role, this.dept);

  final String personId;
  final String role;
  final String dept;
}

class Project {
  const Project({
    required this.id,
    required this.title,
    required this.year,
    required this.format,
    required this.stage,
    required this.media,
    this.orgIds = const [],
    this.ownerId,
    this.logline = '',
    this.credits = const [],
    this.added = const [],
    this.releaseDate,
    this.shared = true,
    this.stills = const [],
    this.poster = true,
    this.working,
  });

  final String id;
  final String title;

  /// The private working title, when a public title has replaced it.
  final String? working;

  /// What the owner calls it: the title they started it with.
  String get workingTitle => working ?? title;
  final String year;
  final String format;
  final String stage;
  final Media media;
  final List<String> orgIds;
  final String? ownerId;
  final String logline;

  /// Verified credits (accepted by the person and the production).
  final List<Credit> credits;

  /// People attached to a project in development; not yet verified credits.
  final List<Credit> added;
  final DateTime? releaseDate;

  /// False while a house keeps the project off its public page.
  final bool shared;

  /// Stills shown after the poster in "Posters and stills".
  final List<Media> stills;

  /// False until the house adds art: a title card stands in.
  final bool poster;

  bool get isReleased => stage == 'Released';

  Project copyWith({
    String? title,
    String? stage,
    String? logline,
    Media? media,
    DateTime? releaseDate,
    bool? shared,
  }) => Project(
    id: id,
    title: title ?? this.title,
    year: year,
    format: format,
    stage: stage ?? this.stage,
    media: media ?? this.media,
    orgIds: orgIds,
    ownerId: ownerId,
    logline: logline ?? this.logline,
    credits: credits,
    added: added,
    releaseDate: releaseDate ?? this.releaseDate,
    shared: shared ?? this.shared,
    stills: stills,
    poster: media != null || poster,
    working: workingTitle,
  );
}

enum OpportunityKind { crew, collab, casting }

class Opportunity {
  const Opportunity({
    required this.id,
    required this.kind,
    required this.role,
    required this.project,
    required this.projectType,
    required this.city,
    required this.dates,
    required this.compensation,
    required this.paid,
    required this.stage,
    required this.about,
    required this.media,
    required this.postedAgo,
    this.orgId,
    this.authorId,
    this.distance,
    this.closesInDays,
    this.language,
    this.lookingFor = const [],
    this.questions = const [],
    this.match = const [],
    this.highlight,
    this.forCrafts = const [],
    this.allowDM,
  });

  final String id;
  final OpportunityKind kind;
  final String role;
  final String project;
  final String projectType;
  final String city;
  final String dates;
  final String compensation;
  final bool paid;
  final String stage;
  final String about;
  final Media media;
  final String postedAgo;
  final String? orgId;
  final String? authorId;
  final String? distance;
  final int? closesInDays;
  final String? language;
  final List<String> lookingFor;
  final List<String> questions;
  final List<String> match;
  final String? highlight;
  final List<String> forCrafts;

  /// Anyone can message about it; otherwise people send interest. Sample
  /// collaborations allow messages.
  final bool? allowDM;
  bool get messageable => allowDM ?? kind == OpportunityKind.collab;

  /// Another role on the same project (the house's private roles).
  Opportunity variant({
    required String id,
    required String role,
    required String about,
    String compensation = 'Paid',
    String postedAgo = '2d',
  }) => Opportunity(
    id: id,
    kind: kind,
    role: role,
    project: project,
    projectType: projectType,
    city: city,
    dates: dates,
    compensation: compensation,
    paid: paid,
    stage: stage,
    about: about,
    media: media,
    postedAgo: postedAgo,
    orgId: orgId,
    authorId: authorId,
    distance: distance,
    closesInDays: closesInDays,
    language: language,
    forCrafts: forCrafts,
  );

  Opportunity copyWith({
    String? city,
    String? dates,
    String? about,
    String? project,
  }) => Opportunity(
    id: id,
    kind: kind,
    role: role,
    project: project ?? this.project,
    projectType: projectType,
    city: city ?? this.city,
    dates: dates ?? this.dates,
    compensation: compensation,
    paid: paid,
    stage: stage,
    about: about ?? this.about,
    media: media,
    postedAgo: postedAgo,
    orgId: orgId,
    authorId: authorId,
    distance: distance,
    closesInDays: closesInDays,
    language: language,
    lookingFor: lookingFor,
    questions: questions,
    match: match,
    highlight: highlight,
    forCrafts: forCrafts,
  );
}

enum EventType {
  screening('Screening', 'Screening or premiere'),
  workshop('Workshop', 'Workshop or masterclass'),
  meetup('Meetup', 'Meetup or networking'),
  festival('Festival', 'Festival or market'),
  talk('Talk', 'Panel or talk'),
  exhibition('Exhibition', 'Exhibition'),
  other('Event', 'Other');

  const EventType(this.label, this.kind);

  /// Short label (ticket stubs).
  final String label;

  /// The category as the composer and event page name it.
  final String kind;
}

class AppEvent {
  const AppEvent({
    required this.id,
    required this.type,
    required this.title,
    required this.hostId,
    required this.city,
    required this.venue,
    required this.start,
    required this.summary,
    required this.media,
    this.end,
    this.projectId,
    this.speakerIds = const [],
    this.interestedCount = 0,
    this.capacity,
    this.cancelled = false,
    this.closed = false,
    this.changed = false,
    this.online = false,
    this.joiningUrl,
    this.link,
    this.audience = const [],
    this.hasCover = true,
  });

  final String id;
  final EventType type;
  final String title;
  final String hostId;
  final String city;
  final String venue;
  final DateTime start;
  final DateTime? end;
  final String summary;
  final Media media;
  final String? projectId;
  final List<String> speakerIds;
  final int interestedCount;
  final int? capacity;
  final bool cancelled;

  /// The organiser stopped taking requests.
  final bool closed;

  /// Edited after people requested places.
  final bool changed;
  final bool online;

  /// Shared only with the organiser and confirmed attendees.
  final String? joiningUrl;

  /// "More information" page (does not register attendees).
  final String? link;

  /// Crafts it is for; empty means everyone.
  final List<String> audience;

  /// False when [media] is a stand-in, not a cover the host chose.
  final bool hasCover;

  AppEvent copyWith({
    EventType? type,
    String? title,
    String? city,
    String? venue,
    DateTime? start,
    DateTime? Function()? end,
    String? summary,
    Media? media,
    int? Function()? capacity,
    bool? cancelled,
    bool? closed,
    bool? changed,
    bool? online,
    String? Function()? joiningUrl,
    String? Function()? link,
    List<String>? audience,
    bool? hasCover,
  }) => AppEvent(
    id: id,
    type: type ?? this.type,
    title: title ?? this.title,
    hostId: hostId,
    city: city ?? this.city,
    venue: venue ?? this.venue,
    start: start ?? this.start,
    end: end == null ? this.end : end(),
    summary: summary ?? this.summary,
    media: media ?? this.media,
    projectId: projectId,
    speakerIds: speakerIds,
    interestedCount: interestedCount,
    capacity: capacity == null ? this.capacity : capacity(),
    cancelled: cancelled ?? this.cancelled,
    closed: closed ?? this.closed,
    changed: changed ?? this.changed,
    online: online ?? this.online,
    joiningUrl: joiningUrl == null ? this.joiningUrl : joiningUrl(),
    link: link == null ? this.link : link(),
    audience: audience ?? this.audience,
    hasCover: hasCover ?? this.hasCover,
  );
}

class Post {
  const Post({
    required this.id,
    required this.authorId,
    required this.time,
    required this.text,
    this.likes = 0,
    this.comments = 0,
    this.project,
    this.media = const [],
    this.aspect = 0.8,
    this.videoDuration,
  });

  final String id;
  final String authorId;
  final String time;
  final String text;
  final int likes;
  final int comments;
  final String? project;
  final List<Media> media;

  /// Width / height of the first media item as published (e.g. 4:5 = 0.8).
  final double aspect;

  /// Set when the post is a video (e.g. "0:40").
  final String? videoDuration;

  bool get isText => media.isEmpty;
  bool get isVideo => videoDuration != null;
  bool get isSet => media.length > 1;
}

class FilmReview {
  const FilmReview({
    required this.personId,
    required this.stars,
    required this.text,
    required this.hoursAgo,
    this.spoiler = false,
  });

  final String personId;
  final double stars;
  final String text;
  final int hoursAgo;
  final bool spoiler;
}

enum ThreadKind { crew, collab, casting, credit, project, direct }

/// What a conversation is about, shown under the last message
/// ("Crew job · Neela Akasham").
class ThreadContext {
  const ThreadContext(this.kind, this.label, this.detail, {this.refId});

  final ThreadKind kind;
  final String label;

  /// "Director of Photography · Neela Akasham"; the inbox shows only the
  /// last part.
  final String detail;
  final String? refId;
}

class Message {
  const Message({
    required this.id,
    required this.fromMe,
    required this.text,
    required this.time,
    this.senderName,
    this.encrypted = false,
    this.replyTo,
    this.unsent = false,
    this.media,
  });

  final String id;
  final bool fromMe;

  /// What it says: with a photo or video, its caption (often none).
  final String text;
  final String time;

  /// A photo, video or document it carries.
  final ChatMedia? media;

  /// The message as one line, for the inbox and quotes.
  String get line => media != null && text.isEmpty ? media!.placeholder : text;

  Message withMedia(ChatMedia m) => Message(
    id: id,
    fromMe: fromMe,
    text: text,
    time: time,
    senderName: senderName,
    encrypted: encrypted,
    replyTo: replyTo,
    unsent: unsent,
    media: m,
  );

  /// The message this one replies to.
  final String? replyTo;

  /// Taken back by the sender: nothing left to show but that it was.
  final bool unsent;

  Message asUnsent() => Message(
    id: id,
    fromMe: fromMe,
    text: unsentText,
    time: time,
    senderName: senderName,
    replyTo: replyTo,
    unsent: true,
  );

  static const unsentText = 'This message was unsent';

  /// Sent encrypted. Older messages weren't.
  final bool encrypted;

  /// Who at a house sent it ("Aditi Ghosh · Konark Pictures").
  final String? senderName;
}

/// A one-tap reply offered on a thread ("Confirm 12 Oct").
class QuickReply {
  const QuickReply(this.label, this.reply);

  final String label;
  final String reply;
}

class Conversation {
  const Conversation({
    required this.id,
    required this.withId,
    required this.updated,
    required this.context,
    required this.messages,
    this.media,
    this.orgOwned = false,
    this.unread = 0,
    this.action,
    this.asId,
    this.deleted = false,
  });

  final String id;

  /// Deleted by the viewer: out of the inbox until a new message comes.
  final bool deleted;

  /// A person or org id.
  final String withId;
  final String updated;

  /// Still shown beside the thread; none for a fresh direct message.
  final Media? media;
  final ThreadContext context;
  final List<Message> messages;

  /// The other side is a production house.
  final bool orgOwned;
  final int unread;
  final QuickReply? action;

  /// The house the viewer talks for in this thread; null for themselves.
  final String? asId;

  Conversation copyWith({
    int? unread,
    List<Message>? messages,
    String? updated,
    bool? deleted,
  }) => Conversation(
    id: id,
    withId: withId,
    updated: updated ?? this.updated,
    media: media,
    context: context,
    messages: messages ?? this.messages,
    orgOwned: orgOwned,
    unread: unread ?? this.unread,
    action: action,
    asId: asId,
    deleted: deleted ?? this.deleted,
  );
}

/// Someone showing interest in one of the viewer's roles.
class Interest {
  const Interest({
    required this.id,
    required this.personId,
    required this.opportunityId,
    required this.time,
    this.note,
    this.answers = const [],
  });

  final String id;
  final String personId;
  final String opportunityId;
  final String time;
  final String? note;

  /// Answers to the role's questions, in order.
  final List<String> answers;
}
