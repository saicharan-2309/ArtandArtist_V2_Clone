import '../../data/personal.dart';
import '../../data/sync.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/app_photo.dart';
import '../../data/profiles.dart';
import '../../data/sample_data.dart';
import '../../data/catalog.dart';

/// The prototype's profile catalogues (`sn`, `Jt`, `D$`, `M$`, `XP`) and the
/// viewer's editable profile, from which the public profile is drawn.

/// A craft a person can work in (`sn`).
class CraftDef {
  const CraftDef(this.id, this.label, this.person);

  final String id;

  /// The craft ("Cinematography").
  final String label;

  /// The person who does it ("Cinematographer"), the default headline.
  final String person;
}

const craftCatalog = [
  CraftDef('director', 'Direction', 'Director'),
  CraftDef('writing', 'Writing', 'Writer'),
  CraftDef('actor', 'Acting', 'Actor'),
  CraftDef('cinematographer', 'Cinematography', 'Cinematographer'),
  CraftDef('camera', 'Camera crew', 'Camera crew'),
  CraftDef('lighting', 'Lighting', 'Gaffer / Lighting'),
  CraftDef('editor', 'Editing', 'Editor'),
  CraftDef('colourist', 'Colour', 'Colourist'),
  CraftDef('sound', 'Sound', 'Sound'),
  CraftDef('music', 'Music', 'Composer / Music'),
  CraftDef('production-design', 'Production design', 'Production designer'),
  CraftDef('costume', 'Costume', 'Costume designer'),
  CraftDef('makeup', 'Make-up & hair', 'Make-up artist'),
  CraftDef('vfx', 'VFX & animation', 'VFX artist'),
  CraftDef('production', 'Production', 'Producer'),
];

CraftDef craftDef(String id) =>
    craftCatalog.firstWhere((c) => c.id == id, orElse: () => craftCatalog[3]);

enum FieldType { multi, choice, number, range }

/// Who sees a detail (`kc`).
enum Visibility {
  public('Everyone', 'On your public profile'),
  productions(
    'Productions',
    'Only people acting for verified production houses',
  ),
  private('Only you', 'Only you. Art and Artist uses it to match roles');

  const Visibility(this.label, this.detail);
  final String label;
  final String detail;
}

/// One professional detail (`Jt`).
class FieldDef {
  const FieldDef(
    this.id,
    this.label,
    this.type,
    this.icon, {
    this.options = const [],
    this.min = 0,
    this.max = 0,
    this.unit = '',
    this.visibility = Visibility.public,
    this.choosable = false,
    this.sensitive = false,
  });

  final String id;
  final String label;
  final FieldType type;
  final IconData icon;
  final List<String> options;
  final int min;
  final int max;
  final String unit;
  final Visibility visibility;

  /// The person picks who sees it.
  final bool choosable;

  /// Left out of summaries (height, build…).
  final bool sensitive;
}

const _playingAge = FieldDef(
  'playingAge',
  'Playing age',
  FieldType.range,
  LucideIcons.user,
  min: 18,
  max: 80,
  unit: 'years',
  choosable: true,
);
const _height = FieldDef(
  'height',
  'Height',
  FieldType.number,
  LucideIcons.ruler,
  min: 120,
  max: 220,
  unit: 'cm',
  visibility: Visibility.productions,
  choosable: true,
  sensitive: true,
);
const _build = FieldDef(
  'build',
  'Build',
  FieldType.choice,
  LucideIcons.user,
  options: ['Slim', 'Athletic', 'Average', 'Muscular', 'Heavy'],
  visibility: Visibility.productions,
  choosable: true,
  sensitive: true,
);
const _hair = FieldDef(
  'hair',
  'Hair',
  FieldType.choice,
  LucideIcons.user,
  options: ['Black', 'Dark brown', 'Brown', 'Grey', 'White', 'Dyed', 'Shaved'],
  visibility: Visibility.productions,
  choosable: true,
  sensitive: true,
);
const _eyes = FieldDef(
  'eyes',
  'Eyes',
  FieldType.choice,
  LucideIcons.eye,
  options: ['Dark brown', 'Brown', 'Hazel', 'Green', 'Grey', 'Blue'],
  visibility: Visibility.productions,
  choosable: true,
  sensitive: true,
);
const _accents = FieldDef(
  'accents',
  'Accents',
  FieldType.multi,
  LucideIcons.languages,
  options: [
    'Hyderabadi',
    'Telangana',
    'Coastal Andhra',
    'Rayalaseema',
    'Madras Tamil',
    'Kongu Tamil',
    'Malabar',
    'Thrissur',
    'Bambaiya',
    'Delhi',
    'Haryanvi',
    'Bhojpuri',
    'Bengali English',
    'British',
    'American',
  ],
);
const _cameras = FieldDef(
  'cameras',
  'Camera systems',
  FieldType.multi,
  LucideIcons.camera,
  options: [
    'ARRI Alexa 35',
    'ARRI Alexa Mini LF',
    'ARRI Alexa Mini',
    'Sony Venice 2',
    'Sony FX9',
    'Sony FX6',
    'RED V-Raptor',
    'RED Komodo',
    'Canon C500',
    'Canon C300',
    'Blackmagic URSA',
    'Film (16 mm)',
    'Film (35 mm)',
  ],
);
const _formats = FieldDef(
  'formats',
  'Formats',
  FieldType.multi,
  LucideIcons.film,
  options: ['Spherical', 'Anamorphic', 'Large format', 'Super 16', 'Vertical'],
);
const _dopSpecial = FieldDef(
  'dopSpecial',
  'Specialisations',
  FieldType.multi,
  LucideIcons.sparkles,
  options: [
    'Night exteriors',
    'Available light',
    'Handheld',
    'Underwater',
    'Aerial',
    'Car work',
    'VFX plates',
    'Documentary',
    'Music video',
    'Commercials',
  ],
);
const _ownsKit = FieldDef(
  'ownsKit',
  'Own kit',
  FieldType.choice,
  LucideIcons.camera,
  options: ['Yes', 'Some', 'No'],
);
const _editSoftware = FieldDef(
  'editSoftware',
  'Software',
  FieldType.multi,
  LucideIcons.monitor,
  options: [
    'Avid Media Composer',
    'Adobe Premiere Pro',
    'DaVinci Resolve',
    'Final Cut Pro',
    'After Effects',
    'Baselight',
  ],
);
const _editFormats = FieldDef(
  'editFormats',
  'Formats',
  FieldType.multi,
  LucideIcons.film,
  options: [
    'Feature',
    'Series',
    'Short',
    'Documentary',
    'Commercial',
    'Music video',
    'Trailer',
  ],
);
const _genres = FieldDef(
  'genres',
  'Genres',
  FieldType.multi,
  LucideIcons.clapperboard,
  options: [
    'Drama',
    'Thriller',
    'Comedy',
    'Action',
    'Horror',
    'Romance',
    'Documentary',
    'Musical',
  ],
);
const _editSpecial = FieldDef(
  'editSpecial',
  'Specialisations',
  FieldType.multi,
  LucideIcons.sparkles,
  options: [
    'Dialogue scenes',
    'Action',
    'Montage',
    'Trailers',
    'Multicam',
    'Conform and online',
    'Grading',
  ],
);
const _soundAreas = FieldDef(
  'soundAreas',
  'Areas',
  FieldType.multi,
  LucideIcons.mic,
  options: [
    'Location recording',
    'Boom operation',
    'Dialogue editing',
    'Sound design',
    'Foley',
    'Mixing',
    'Dolby Atmos',
    'Music recording',
  ],
);
const _soundTools = FieldDef(
  'soundTools',
  'Tools',
  FieldType.multi,
  LucideIcons.wrench,
  options: [
    'Sound Devices',
    'Zoom F8',
    'Pro Tools',
    'Nuendo',
    'Reaper',
    'iZotope RX',
    'Lectrosonics wireless',
  ],
);

/// A page of craft details (`D$`).
class DetailSet {
  const DetailSet(this.id, this.label, this.fields);

  final String id;
  final String label;
  final List<FieldDef> fields;
}

const detailSets = {
  'acting': DetailSet('acting', 'Acting details', [
    _playingAge,
    _height,
    _build,
    _hair,
    _eyes,
    _accents,
  ]),
  'camera': DetailSet('camera', 'Camera details', [
    _cameras,
    _formats,
    _dopSpecial,
    _ownsKit,
  ]),
  'editing': DetailSet('editing', 'Editing details', [
    _editSoftware,
    _editFormats,
    _genres,
    _editSpecial,
  ]),
  'sound': DetailSet('sound', 'Sound details', [
    _soundAreas,
    _soundTools,
    _ownsKit,
  ]),
};

/// What each craft asks for (`M$`): detail sets, skill families and how
/// its work is named.
class CraftWork {
  const CraftWork({
    this.sets = const [],
    this.skills = const [],
    this.reel,
    this.images,
    this.prompt = 'Add your work',
  });

  final List<String> sets;
  final List<String> skills;

  /// What "Ways to be found" asks for when there's no work yet.
  final String prompt;

  /// "Reel", "Showreel"; null when the craft has no showreel.
  final String? reel;

  /// "Frames", "Portfolio"; null when the craft shares links only.
  final String? images;
}

const _crafts = <String, CraftWork>{
  'actor': CraftWork(
    sets: ['acting'],
    skills: ['dance', 'combat', 'riding', 'water', 'music', 'sports'],
    reel: 'Showreel',
    images: 'Headshots and stills',
    prompt: 'Add a showreel',
  ),
  'cinematographer': CraftWork(
    sets: ['camera'],
    skills: ['movement'],
    reel: 'Reel',
    images: 'Frames',
    prompt: 'Add your reel and frames',
  ),
  'camera': CraftWork(
    sets: ['camera'],
    skills: ['movement'],
    reel: 'Reel',
    images: 'Frames',
    prompt: 'Add frames from your work',
  ),
  'lighting': CraftWork(
    sets: ['camera'],
    skills: ['movement'],
    reel: 'Reel',
    images: 'Frames',
    prompt: 'Add frames from your work',
  ),
  'editor': CraftWork(
    sets: ['editing'],
    reel: 'Reel',
    images: 'Frames',
    prompt: 'Add your reel',
  ),
  'colourist': CraftWork(
    sets: ['editing'],
    reel: 'Reel',
    images: 'Before and after',
    prompt: 'Add your reel',
  ),
  'vfx': CraftWork(
    sets: ['editing'],
    reel: 'Reel',
    images: 'Frames',
    prompt: 'Add your reel',
  ),
  'sound': CraftWork(
    sets: ['sound'],
    skills: ['music'],
    reel: 'Reel',
    images: 'Session photos',
  ),
  'music': CraftWork(
    sets: ['sound'],
    skills: ['music'],
    reel: 'Reel',
    images: 'Session photos',
  ),
  'writing': CraftWork(prompt: 'Add a writing sample link'),
  'makeup': CraftWork(images: 'Portfolio', prompt: 'Add your portfolio'),
  'costume': CraftWork(images: 'Portfolio', prompt: 'Add your portfolio'),
  'production-design': CraftWork(
    images: 'Portfolio',
    prompt: 'Add your portfolio',
  ),
};

CraftWork craftWork(String id) =>
    _crafts[id] ?? const CraftWork(images: 'Portfolio');

List<DetailSet> setsFor(List<String> crafts) => [
  for (final id in {for (final c in crafts) ...craftWork(c).sets})
    detailSets[id]!,
];

List<String> skillFamiliesFor(List<String> crafts) => [
  ...{for (final c in crafts) ...craftWork(c).skills},
];

/// A family of skills, with levels or a certification (`JP`).
class SkillFamily {
  const SkillFamily(
    this.id,
    this.label, {
    this.levels = const [],
    this.cert = false,
  });

  final String id;
  final String label;
  final List<String> levels;
  final bool cert;
}

const skillFamilies = [
  SkillFamily('dance', 'Dance', levels: ['Trained', 'Professional']),
  SkillFamily(
    'combat',
    'Combat and stunts',
    levels: ['Basic', 'Confident', 'Performance standard'],
    cert: true,
  ),
  SkillFamily(
    'riding',
    'Riding and driving',
    levels: ['Basic', 'Confident', 'Performance standard'],
  ),
  SkillFamily(
    'water',
    'Water',
    levels: ['Basic', 'Confident', 'Performance standard'],
    cert: true,
  ),
  SkillFamily('music', 'Music and voice', levels: ['Trained', 'Professional']),
  SkillFamily('sports', 'Sports'),
  SkillFamily('movement', 'Camera movement', cert: true),
];

SkillFamily? familyOf(String id) =>
    skillFamilies.where((f) => f.id == id).firstOrNull;

/// One skill in the catalogue (`XP`).
class SkillDef {
  const SkillDef(this.family, this.label, [this.synonyms = const []]);

  final String family;
  final String label;
  final List<String> synonyms;

  String get id => label.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-');
}

const skillCatalog = [
  SkillDef('dance', 'Bharatanatyam', ['bharatnatyam']),
  SkillDef('dance', 'Kathak'),
  SkillDef('dance', 'Kuchipudi'),
  SkillDef('dance', 'Mohiniyattam'),
  SkillDef('dance', 'Odissi'),
  SkillDef('dance', 'Contemporary'),
  SkillDef('dance', 'Hip-hop', ['hiphop']),
  SkillDef('dance', 'Bollywood'),
  SkillDef('dance', 'Folk dance'),
  SkillDef('combat', 'Stage combat'),
  SkillDef('combat', 'Kalaripayattu', ['kalari']),
  SkillDef('combat', 'Martial arts', ['karate', 'kung fu']),
  SkillDef('combat', 'Sword fighting', ['fencing']),
  SkillDef('combat', 'Falls and tumbling'),
  SkillDef('combat', 'Wire work', ['harness']),
  SkillDef('riding', 'Horse riding'),
  SkillDef('riding', 'Two-wheeler', ['bike', 'motorcycle', 'scooter']),
  SkillDef('riding', 'Car (manual)'),
  SkillDef('riding', 'Car (automatic)'),
  SkillDef('riding', 'Heavy vehicle'),
  SkillDef('riding', 'Cycling'),
  SkillDef('water', 'Swimming'),
  SkillDef('water', 'Free diving'),
  SkillDef('water', 'Scuba diving'),
  SkillDef('music', 'Carnatic singing'),
  SkillDef('music', 'Hindustani singing'),
  SkillDef('music', 'Playback singing'),
  SkillDef('music', 'Guitar'),
  SkillDef('music', 'Tabla'),
  SkillDef('music', 'Mridangam'),
  SkillDef('music', 'Keyboard', ['piano']),
  SkillDef('music', 'Violin'),
  SkillDef('sports', 'Cricket'),
  SkillDef('sports', 'Football'),
  SkillDef('sports', 'Kabaddi'),
  SkillDef('sports', 'Yoga'),
  SkillDef('sports', 'Boxing'),
  SkillDef('sports', 'Athletics', ['running']),
  SkillDef('movement', 'Steadicam'),
  SkillDef('movement', 'Gimbal'),
  SkillDef('movement', 'Drone', ['uav']),
  SkillDef('movement', 'Crane and jib'),
  SkillDef('movement', 'Dolly'),
];

SkillDef? skillDef(String id) =>
    skillCatalog.where((s) => s.id == id).firstOrNull;

/// Skills matching a search, the person's own families first (`Dw`).
List<SkillDef> searchSkills(String q, [List<String> families = const []]) {
  final n = q.trim().toLowerCase();
  int rank(SkillDef s) =>
      families.contains(s.family) ? families.indexOf(s.family) : 99;
  return skillCatalog
      .where(
        (s) =>
            n.isEmpty ||
            s.label.toLowerCase().contains(n) ||
            s.synonyms.any((x) => x.contains(n)),
      )
      .toList()
    ..sort((a, b) => rank(a).compareTo(rank(b)));
}

const maxSkills = 20;

const workTypes = [
  'Feature',
  'Series',
  'Short',
  'Documentary',
  'Ad film',
  'Music video',
  'Theatre',
];

const experienceOptions = <String, String>{
  'lt2': 'Under 2 years',
  '2-5': '2 to 5 years',
  '5-10': '5 to 10 years',
  '10+': '10+ years',
};

const workLanguagesAll = [
  'Telugu',
  'Hindi',
  'English',
  'Tamil',
  'Malayalam',
  'Kannada',
  'Marathi',
  'Bengali',
  'Gujarati',
  'Punjabi',
  'Odia',
  'Urdu',
];

class PickedSkill {
  const PickedSkill(this.id, {this.level, this.cert});

  final String id;
  final String? level;
  final String? cert;

  PickedSkill copyWith({String? Function()? level, String? Function()? cert}) =>
      PickedSkill(
        id,
        level: level == null ? this.level : level(),
        cert: cert == null ? this.cert : cert(),
      );
}

class ProfileLink {
  const ProfileLink(this.label, this.url);

  final String label;
  final String url;
}

/// A featured project or external piece of work (`featuredWork`).
class FeaturedWork {
  const FeaturedWork.project(this.id, this.projectId) : title = '', url = '';
  const FeaturedWork.external(this.id, this.title, this.url) : projectId = null;

  final String id;
  final String? projectId;
  final String title;
  final String url;

  bool get isProject => projectId != null;
}

/// The image that introduces the person on their profile (`profileCover`).
class CoverChoice {
  const CoverChoice({
    this.kind = 'auto',
    this.index,
    this.projectId,
    this.higher = false,
    this.focusX = 50,
    this.focusY = 30,
    this.subject = 22,
  });

  /// 'auto', 'portrait', 'showreel', 'portfolio' or 'project'.
  final String kind;
  final int? index;
  final String? projectId;

  /// Identity placed "Slightly higher" instead of lower-middle.
  final bool higher;
  final double focusX;
  final double focusY;

  /// Protected subject height, % of the image.
  final double subject;

  CoverChoice copyWith({
    String? kind,
    int? Function()? index,
    String? Function()? projectId,
    bool? higher,
    double? focusX,
    double? focusY,
    double? subject,
  }) => CoverChoice(
    kind: kind ?? this.kind,
    index: index == null ? this.index : index(),
    projectId: projectId == null ? this.projectId : projectId(),
    higher: higher ?? this.higher,
    focusX: focusX ?? this.focusX,
    focusY: focusY ?? this.focusY,
    subject: subject ?? this.subject,
  );

  Alignment get alignment => Alignment((focusX - 50) / 50, (focusY - 50) / 50);
}

/// Everything the viewer edits on their profile.
class ProfileEdit {
  const ProfileEdit({
    required this.craft,
    this.otherCrafts = const [],
    this.specialisation = '',
    this.details = const {},
    this.visibility = const {},
    this.skills = const [],
    this.suggested = const [],
    this.experience,
    this.links = const [],
    this.workTypes = const [],
    this.openToTravel = false,
    this.cover = const CoverChoice(),
    this.avatarAlign = Alignment.center,
    this.featured = const [],
    this.reelDraft,
    this.phone,
  });

  final String craft;
  final List<String> otherCrafts;
  final String specialisation;

  /// Field id → a list of words, a word, a number or a range.
  final Map<String, Object> details;
  final Map<String, Visibility> visibility;
  final List<PickedSkill> skills;
  final List<String> suggested;
  final String? experience;
  final List<ProfileLink> links;
  final List<String> workTypes;
  final bool openToTravel;
  final CoverChoice cover;
  final Alignment avatarAlign;
  final List<FeaturedWork> featured;

  /// A device-only showreel kept private until uploads exist.
  final Reel? reelDraft;

  /// Verified mobile number, or null.
  final String? phone;

  List<String> get crafts => [craft, ...otherCrafts];

  Visibility visibilityOf(FieldDef f) => visibility[f.id] ?? f.visibility;

  ProfileEdit copyWith({
    String? craft,
    List<String>? otherCrafts,
    String? specialisation,
    Map<String, Object>? details,
    Map<String, Visibility>? visibility,
    List<PickedSkill>? skills,
    List<String>? suggested,
    String? Function()? experience,
    List<ProfileLink>? links,
    List<String>? workTypes,
    bool? openToTravel,
    CoverChoice? cover,
    Alignment? avatarAlign,
    List<FeaturedWork>? featured,
    Reel? Function()? reelDraft,
    String? Function()? phone,
  }) => ProfileEdit(
    craft: craft ?? this.craft,
    otherCrafts: otherCrafts ?? this.otherCrafts,
    specialisation: specialisation ?? this.specialisation,
    details: details ?? this.details,
    visibility: visibility ?? this.visibility,
    skills: skills ?? this.skills,
    suggested: suggested ?? this.suggested,
    experience: experience == null ? this.experience : experience(),
    links: links ?? this.links,
    workTypes: workTypes ?? this.workTypes,
    openToTravel: openToTravel ?? this.openToTravel,
    cover: cover ?? this.cover,
    avatarAlign: avatarAlign ?? this.avatarAlign,
    featured: featured ?? this.featured,
    reelDraft: reelDraft == null ? this.reelDraft : reelDraft(),
    phone: phone == null ? this.phone : phone(),
  );
}

/// The viewer's profile as the prototype seeds it (`bc.kiran`).
class ProfileEditNotifier extends Notifier<ProfileEdit> {
  @override
  ProfileEdit build() => switch (Sample.viewerId) {
    _ when ref.watch(personalProvider) != null => profileEditFrom(
      ref.watch(personalProvider)!.profile,
    ).copyWith(phone: () => ref.watch(personalProvider)!.verifiedPhone),
    'tara' => const ProfileEdit(
      craft: 'actor',
      details: {
        'playingAge': [24, 32],
        'height': 165,
        'build': 'Slim',
        'hair': 'Black',
        'eyes': 'Dark brown',
        'accents': ['Bambaiya', 'Malabar'],
      },
      skills: [
        PickedSkill('kathak', level: 'Trained'),
        PickedSkill('swimming', level: 'Confident'),
        PickedSkill('two-wheeler', level: 'Confident'),
        PickedSkill('stage-combat', level: 'Basic'),
      ],
      experience: '2-5',
      workTypes: ['Series', 'Feature', 'Theatre'],
    ),
    'aditi' => const ProfileEdit(craft: 'production'),
    'kiran' => _kiran,
    // Anyone else starts from their own craft, with nothing filled in.
    _ => ProfileEdit(craft: ref.read(catalogProvider).viewer.craft),
  };

  static const _kiran = ProfileEdit(
    craft: 'cinematographer',
    details: {
      'cameras': ['ARRI Alexa Mini LF', 'Sony Venice 2', 'RED V-Raptor'],
      'formats': ['Anamorphic', 'Large format'],
      'dopSpecial': ['Night exteriors', 'Available light', 'Handheld'],
      'ownsKit': 'Some',
    },
    skills: [
      PickedSkill('gimbal'),
      PickedSkill('drone', cert: 'DGCA remote pilot'),
      PickedSkill('steadicam'),
    ],
    experience: '10+',
    links: [ProfileLink('IMDb', 'https://www.imdb.com/')],
    workTypes: ['Feature', 'Series', 'Ad film'],
    featured: [
      FeaturedWork.external(
        'w1',
        'Kaaval · camera tests',
        'https://vimeo.com/',
      ),
    ],
    phone: '9876543210',
  );

  void set(ProfileEdit e) {
    state = e;
    ref.read(dbSyncProvider).saveProfileEdit(e);
  }
}

final viewerEditProfileProvider =
    NotifierProvider<ProfileEditNotifier, ProfileEdit>(ProfileEditNotifier.new);

/// "ARRI Alexa Mini LF, Sony Venice 2 +1" (`vu`).
String summary(List<String> items, [int show = 3]) => items.isEmpty
    ? ''
    : items.length <= show
    ? items.join(', ')
    : '${items.take(show).join(', ')} +${items.length - show}';

/// A field's value as words (`s7`).
List<String> fieldWords(FieldDef f, Object? v) => switch (v) {
  null => const [],
  final List<String> l => l,
  final String s => [s],
  final int n => ['$n ${f.unit}'],
  final List<int> r => ['${r[0]}–${r[1]} ${f.unit}'],
  _ => const [],
};

/// The public "Professional details" built from the edit (what the
/// profile page shows), keeping Experience and Work first and last.
/// [all] shows every detail given: the database has already left out
/// the ones this viewer may not see.
List<Detail> detailsFrom(ProfileEdit e, {bool all = false}) => [
  if (e.experience != null)
    Detail(
      LucideIcons.briefcase,
      'Experience',
      experienceOptions[e.experience]!,
    ),
  for (final set in setsFor(e.crafts))
    for (final f in set.fields)
      if (e.details[f.id] != null &&
          (all || e.visibilityOf(f) == Visibility.public))
        Detail(f.icon, f.label, fieldWords(f, e.details[f.id]).join(', ')),
  if (e.workTypes.isNotEmpty)
    Detail(LucideIcons.film, 'Work', e.workTypes.join(', ')),
];

/// Skills as the profile shows them.
List<Skill> skillsFrom(ProfileEdit e) => [
  for (final s in e.skills)
    Skill(skillDef(s.id)?.label ?? s.id, note: s.cert ?? s.level),
  for (final s in e.suggested) Skill(s),
];

/// The viewer's portfolio images' media, for the cover chooser.
List<Media> viewerImages(List<WorkImage> portfolio) => [
  for (final w in portfolio) w.media,
];

String get viewerId => Sample.viewerId;
