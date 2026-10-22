import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/widgets/app_photo.dart';
import 'sample_data.dart';

/// A portfolio still with its caption ("Neeli Raat · night exterior").
class WorkImage {
  const WorkImage(this.media, this.caption, {this.align = Alignment.center});

  final Media media;
  final String caption;

  /// Framing chosen with "Reposition".
  final Alignment align;
}

class Skill {
  const Skill(this.label, {this.note});

  final String label;

  /// Certification or level ("DGCA remote pilot", "Trained").
  final String? note;
}

/// One line under "Professional details".
class Detail {
  const Detail(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;
}

class Reel {
  const Reel(this.title, this.cover, this.duration, {this.url, this.file});

  final String title;
  final Media cover;
  final String duration;

  /// YouTube or Vimeo address, for linked reels.
  final String? url;

  /// A video on this device (private draft until uploads exist).
  final String? file;
}

/// The parts of a profile beyond [Person]: bio, work, skills and details.
class ProfileExtra {
  const ProfileExtra({
    this.skills = const [],
    this.details = const [],
    this.links = const [],
    this.workLinks = const [],
    this.reel,
  });

  final List<Skill> skills;
  final List<Detail> details;

  ProfileExtra copyWith({
    List<Skill>? skills,
    List<Detail>? details,
    List<String>? links,
    List<String>? workLinks,
    Reel? reel,
  }) => ProfileExtra(
    skills: skills ?? this.skills,
    details: details ?? this.details,
    links: links ?? this.links,
    workLinks: workLinks ?? this.workLinks,
    reel: reel ?? this.reel,
  );
  final List<String> links;

  /// Featured external work ("Kaaval · camera tests").
  final List<String> workLinks;
  final Reel? reel;
}

/// A credit a production has issued that the person hasn't accepted yet.
class PendingCredit {
  const PendingCredit({
    required this.id,
    required this.orgId,
    required this.projectId,
    required this.role,
    String? workingRole,
  }) : workingRole = workingRole ?? role;

  final String id;
  final String orgId;
  final String projectId;

  /// The credit line as issued ("DoP, Episode 6 (additional photography)").
  final String role;

  /// What the production added them as on the project.
  final String workingRole;
}

abstract final class Profiles {
  static Media _m(String key) => Sample.media[key]!;

  static final bios = <String, String>{
    'aditi':
        'Line producer on Telugu and Malayalam features. I work with Konark Pictures and Tidewater Films, mostly from prep to wrap.',
    'kiran':
        'Cinematographer working across Telugu and Hindi features, series and brand films. I like available light, long lenses and crews that talk to each other. Most at home on nights and monsoon exteriors.',
    'tara':
        'Mumbai-based actor trained at a theatre repertory in Kochi. Four years on stage, two in series. Hindi, Malayalam and English. Comfortable with physical, dialogue-light work.',
    'sameer':
        'Gaffer for twelve years, mostly Telugu features and ad films. I light for the lens the DP chose, keep the set quiet and the cables tidy, and can rig a night exterior in an hour.',
    'sana':
        'First AC on features and series. Focus is a trust job; I check marks twice and keep the camera team calm on long days. Comfortable on Alexa and Venice.',
    'rhea':
        "Colourist in Hyderabad. I grade features, series and brand films, and like to start from the DP's intent rather than a preset look.",
    'devika':
        'Director working in Telugu and Hindi. Short films first, now a first feature in development. I rehearse a lot and shoot fast.',
    'ishaan':
        'Production designer for period and contemporary work. I build sets that actors can live in, and keep a tight art department.',
    'nandini':
        "Costume designer for features and series. I research each character's wardrobe from the script outward and keep continuity notes for every look.",
    'farhan':
        'Location sound recordist. Clean dialogue first, then atmospheres. Own kit, own boom operator, available for travel.',
    'meera':
        'Film editor based in Kochi. Narrative features and documentaries; I like to cut early and show rough assemblies often.',
    'arjun':
        'Director in Mumbai. Two features and a run of commercials. I work closely with the DP from the first location visit.',
    'vikram':
        'Cinematographer with a bias for natural light and handheld. Features, music videos and branded films across South India.',
    'zoya':
        'Editor for series and shorts. Fast turnarounds, tidy project files, and a good ear for dialogue.',
    'anvi':
        'Cinematographer early in her feature career. Documentary roots, so I am comfortable with small crews and changing light.',
    'raghu':
        'Camera operator, handheld and gimbal. Ten years on commercials and features; I move with the actor, not around them.',
    'kabir':
        'Writer-director. I write for specific locations and keep scripts short enough to shoot.',
  };

  static final portfolios = <String, List<WorkImage>>{
    'aditi': [WorkImage(_m('set-1'), ''), WorkImage(_m('pf-1'), '')],
    'kiran': [
      WorkImage(_m('pf-1'), 'Neeli Raat · night exterior'),
      WorkImage(_m('pf-2'), 'Monsoon Letters · 2nd unit'),
      WorkImage(_m('pf-3'), 'Fault Lines · Ep 4'),
      WorkImage(_m('pf-4'), 'Salt · opening'),
      WorkImage(_m('pf-5'), 'Kaaval · test'),
      WorkImage(_m('pf-6'), 'Kaaval · Rajasthan unit'),
    ],
    'tara': [
      WorkImage(_m('tpf-1'), 'Fault Lines · Ep 2'),
      WorkImage(_m('tpf-2'), 'Two Rooms · stage'),
      WorkImage(_m('tpf-3'), 'Home Loan Film · test'),
    ],
    'sameer': [
      WorkImage(_m('sameer-1'), 'Charminar night · key light'),
      WorkImage(_m('pf-3'), 'Fault Lines · night interiors'),
      WorkImage(_m('chairain'), 'Chai in rain · practicals'),
    ],
    'sana': [
      WorkImage(_m('pf-5'), 'Kaaval · focus test'),
      WorkImage(_m('pf-6'), 'Kaaval · desert unit'),
      WorkImage(_m('pf-2'), 'Monsoon Letters · 2nd unit'),
    ],
    'rhea': [
      WorkImage(_m('neela'), 'Neeli Raat · grade'),
      WorkImage(_m('neonmonsoon'), 'Neon Monsoon · look'),
      WorkImage(_m('saltwater'), 'Salt · final grade'),
    ],
    'devika': [
      WorkImage(_m('rushikonda'), 'Rushikonda · recce'),
      WorkImage(_m('coastline'), 'Coastline · still'),
      WorkImage(_m('quiet'), 'Quiet Hours · frame'),
    ],
    'ishaan': [
      WorkImage(_m('set-1'), 'Set build · day 3'),
      WorkImage(_m('set-2'), 'Set dressing · interior'),
      WorkImage(_m('homeloan'), 'Home Loan · set'),
    ],
    'nandini': [
      WorkImage(_m('kaaval-1'), 'Kaaval · wardrobe'),
      WorkImage(_m('journalist'), 'Journalist · costume test'),
      WorkImage(_m('paperboats'), 'Paper Boats · look book'),
    ],
    'farhan': [
      WorkImage(_m('backwaters'), 'Backwaters · location sound'),
      WorkImage(_m('chai'), 'Morning Ritual · foley'),
    ],
    'meera': [
      WorkImage(_m('paperboats'), 'Paper Boats · cut'),
      WorkImage(_m('backwaters'), 'Backwaters · assembly'),
      WorkImage(_m('quiet'), 'Quiet Hours · grade review'),
    ],
    'arjun': [
      WorkImage(_m('faultlines'), 'Fault Lines · frame'),
      WorkImage(_m('salt2'), 'Salt · opening'),
      WorkImage(_m('neela'), 'Neeli Raat · test'),
    ],
    'vikram': [
      WorkImage(_m('vikramreel'), 'Showreel frame'),
      WorkImage(_m('salt'), 'Salt · night exterior'),
      WorkImage(_m('pf-4'), 'Salt · opening'),
    ],
    'zoya': [
      WorkImage(_m('zoya-v'), 'Edit suite'),
      WorkImage(_m('neonmonsoon'), 'Neon Monsoon · cut'),
    ],
    'anvi': [
      WorkImage(_m('quiet'), 'Quiet Hours · frame'),
      WorkImage(_m('coastline'), 'Coastline · dawn'),
      WorkImage(_m('saltwater'), 'Salt · water'),
    ],
    'raghu': [
      WorkImage(_m('pf-6'), 'Kaaval · handheld'),
      WorkImage(_m('pf-3'), 'Fault Lines · operator'),
      WorkImage(_m('salt2'), 'Salt · tracking'),
    ],
    'kabir': [
      WorkImage(_m('journalist'), 'Journalist · frame'),
      WorkImage(_m('chai'), 'Morning Ritual · frame'),
    ],
  };

  static String experience(String range) => switch (range) {
    '10+' => '10+ years',
    '5-10' => '5–10 years',
    '2-5' => '2–5 years',
    _ => '$range years',
  };

  static final extras = <String, ProfileExtra>{
    'kiran': ProfileExtra(
      skills: const [
        Skill('Gimbal'),
        Skill('Drone', note: 'DGCA remote pilot'),
        Skill('Steadicam'),
      ],
      details: [
        Detail(LucideIcons.briefcase, 'Experience', experience('10+')),
        const Detail(
          LucideIcons.camera,
          'Camera systems',
          'ARRI Alexa Mini LF, Sony Venice 2, RED V-Raptor',
        ),
        const Detail(LucideIcons.film, 'Formats', 'Anamorphic, Large format'),
        const Detail(
          LucideIcons.sparkles,
          'Specialisations',
          'Night exteriors, Available light, Handheld',
        ),
        const Detail(LucideIcons.camera, 'Own kit', 'Some'),
        const Detail(LucideIcons.film, 'Work', 'Feature, Series, Ad film'),
      ],
      links: const ['IMDb'],
      workLinks: const ['Kaaval · camera tests'],
      reel: Reel('Showreel 2026', _m('reel-kiran'), '2:41'),
    ),
    'tara': ProfileExtra(
      skills: const [
        Skill('Kathak', note: 'Trained'),
        Skill('Swimming', note: 'Confident'),
        Skill('Two-wheeler', note: 'Confident'),
        Skill('Stage combat', note: 'Basic'),
      ],
      details: [
        Detail(LucideIcons.briefcase, 'Experience', experience('2-5')),
        const Detail(LucideIcons.user, 'Playing age', '24–32'),
        const Detail(LucideIcons.ruler, 'Height', '165 cm'),
        const Detail(LucideIcons.user, 'Build', 'Slim'),
        const Detail(LucideIcons.palette, 'Hair · Eyes', 'Black · Dark brown'),
        const Detail(LucideIcons.languages, 'Accents', 'Bambaiya, Malabar'),
        const Detail(LucideIcons.film, 'Work', 'Series, Feature, Theatre'),
      ],
      reel: Reel('Acting reel', _m('reel-tara'), '1:52'),
    ),
    'sameer': ProfileExtra(
      skills: const [Skill('Crane and jib'), Skill('Dolly')],
      details: [
        Detail(LucideIcons.briefcase, 'Experience', experience('10+')),
        const Detail(LucideIcons.lightbulb, 'Own kit', 'Yes'),
        const Detail(LucideIcons.film, 'Work', 'Feature, Ad film, Series'),
      ],
      links: const ['IMDb'],
      reel: Reel('Lighting reel', _m('sameer-1'), '1:48'),
    ),
    'sana': ProfileExtra(
      skills: const [Skill('Gimbal'), Skill('Steadicam')],
      details: [
        Detail(LucideIcons.briefcase, 'Experience', experience('5-10')),
        const Detail(
          LucideIcons.camera,
          'Camera systems',
          'ARRI Alexa Mini LF, Sony Venice 2',
        ),
        const Detail(LucideIcons.film, 'Formats', 'Spherical, Anamorphic'),
        const Detail(LucideIcons.camera, 'Own kit', 'No'),
        const Detail(LucideIcons.clapperboard, 'Work', 'Feature, Series'),
      ],
      links: const ['IMDb'],
      reel: Reel('Focus reel', _m('quiet'), '1:12'),
    ),
    'vikram': ProfileExtra(
      skills: const [
        Skill('Drone', note: 'DGCA remote pilot'),
        Skill('Gimbal'),
      ],
      details: [
        Detail(LucideIcons.briefcase, 'Experience', experience('10+')),
        const Detail(
          LucideIcons.camera,
          'Camera systems',
          'ARRI Alexa 35, Sony FX6',
        ),
        const Detail(LucideIcons.film, 'Formats', 'Spherical'),
        const Detail(
          LucideIcons.sparkles,
          'Specialisations',
          'Available light, Handheld, Music video',
        ),
        const Detail(LucideIcons.camera, 'Own kit', 'Some'),
        const Detail(LucideIcons.film, 'Work', 'Feature, Music video, Ad film'),
      ],
      links: const ['IMDb'],
      reel: Reel('Showreel 2026', _m('vikramreel'), '2:05'),
    ),
    'rhea': ProfileExtra(
      details: [
        Detail(LucideIcons.briefcase, 'Experience', experience('5-10')),
        const Detail(
          LucideIcons.film,
          'Formats',
          'Feature, Series, Commercial',
        ),
        const Detail(
          LucideIcons.monitor,
          'Software',
          'DaVinci Resolve, Baselight',
        ),
        const Detail(LucideIcons.sparkles, 'Specialisations', 'Grading'),
        const Detail(LucideIcons.film, 'Work', 'Feature, Series, Ad film'),
      ],
      links: const ['IMDb'],
      reel: Reel('Grade reel', _m('saltwater'), '1:30'),
    ),
    'meera': ProfileExtra(
      details: [
        Detail(LucideIcons.briefcase, 'Experience', experience('5-10')),
        const Detail(LucideIcons.film, 'Formats', 'Feature, Documentary'),
        const Detail(
          LucideIcons.monitor,
          'Software',
          'Avid Media Composer, DaVinci Resolve',
        ),
        const Detail(LucideIcons.drama, 'Genres', 'Drama, Romance'),
        const Detail(LucideIcons.clapperboard, 'Work', 'Feature, Documentary'),
      ],
      links: const ['IMDb'],
      reel: Reel('Editing reel', _m('paperboats'), '2:20'),
    ),
    'farhan': ProfileExtra(
      details: [
        Detail(LucideIcons.briefcase, 'Experience', experience('10+')),
        const Detail(
          LucideIcons.mic,
          'Areas',
          'Location recording, Boom operation',
        ),
        const Detail(
          LucideIcons.audioLines,
          'Kit',
          'Sound Devices, Lectrosonics wireless',
        ),
        const Detail(LucideIcons.mic, 'Own kit', 'Yes'),
        const Detail(LucideIcons.clapperboard, 'Work', 'Feature, Series'),
      ],
      links: const ['IMDb'],
      reel: Reel('Location sound', _m('backwaters'), '1:05'),
    ),
  };

  static ProfileExtra extra(String personId) =>
      extras[personId] ?? const ProfileExtra();

  /// Credits issued to the viewer that are waiting for them.
  static const pendingCredits = [
    PendingCredit(
      id: 'pc-faultlines-ep6',
      orgId: 'bluelotus',
      projectId: 'faultlines',
      role: 'DoP, Episode 6 (additional photography)',
      workingRole: 'Additional photography, Episode 6',
    ),
  ];
}
