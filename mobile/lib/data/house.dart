import 'personal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/session.dart';
import '../core/storage/local_cache.dart';
import '../core/widgets/app_photo.dart';
import 'models.dart';
import 'sample_data.dart';
import 'sync.dart';
import 'user_content.dart';
import 'world.dart';

/// Who the viewer is acting as: 'self' or a house id.
class Acting extends Notifier<String> {
  @override
  String build() =>
      ref.read(prefsBoxProvider).get(AppSession.actingKey) ?? 'self';
  void set(String id) => state = id;
}

final actingProvider = NotifierProvider<Acting, String>(Acting.new);

/// The viewer's place in a house.
class Membership {
  const Membership(
    this.orgId,
    this.role, {
    this.canIssueCredits = true,
    this.owner = false,
  });

  final String orgId;

  /// Set the house up: runs its team and can't leave it.
  final bool owner;

  /// Their job at the house ("Producer").
  final String role;
  final bool canIssueCredits;
}

/// Houses the viewer belongs to. In the sample world only Aditi acts for
/// houses (Konark and Tidewater); houses set up on this device are added
/// after verification is submitted.
class Memberships extends Notifier<List<Membership>> {
  @override
  List<Membership> build() =>
      ref.watch(personalProvider)?.memberships ??
      switch (Sample.viewerId) {
        'aditi' => const [
          Membership('konark', 'Line Producer'),
          Membership('tidewater', 'Line Producer'),
        ],
        _ => const [],
      };

  void add(Membership m) => state = [...state, m];

  void leave(String orgId) {
    state = [
      for (final m in state)
        if (m.orgId != orgId) m,
    ];
    ref.read(dbSyncProvider).leaveHouse(orgId);
  }
}

final membershipsProvider = NotifierProvider<Memberships, List<Membership>>(
  Memberships.new,
);

/// Houses waiting for the Art and Artist team to check them.
class _Pending extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};
  void add(String id) => state = {...state, id};
}

final pendingHousesProvider = NotifierProvider<_Pending, Set<String>>(
  _Pending.new,
);

/// Other people at each house (the viewer is listed from [Membership]).
const houseTeams = <String, List<(String, String)>>{};

/// Someone on a house's team.
class TeamMember {
  const TeamMember(
    this.personId, {
    required this.title,
    this.owner = false,
    this.canIssueCredits = false,
  });

  final String personId;
  final String title;
  final bool owner;
  final bool canIssueCredits;
}

/// A house's team, owner first. From the database once signed in (members
/// only see it); in the sample world, the viewer's own membership.
final houseTeamProvider = FutureProvider.family<List<TeamMember>, String>((
  ref,
  orgId,
) async {
  if (ref.watch(personalProvider) != null) {
    final rows = await Supabase.instance.client.rpc<List<dynamic>>(
      'house_team',
      params: {'house': orgId},
    );
    return [
      for (final r in rows)
        TeamMember(
          r['person_id'] as String,
          title: r['title'] as String? ?? '',
          owner: r['role'] == 'owner',
          canIssueCredits: r['can_issue_credits'] as bool? ?? false,
        ),
    ];
  }
  final me = ref
      .watch(membershipsProvider)
      .where((m) => m.orgId == orgId)
      .firstOrNull;
  return [
    if (me != null)
      TeamMember(
        Sample.viewerId,
        title: me.role,
        owner: me.owner,
        canIssueCredits: me.canIssueCredits,
      ),
  ];
});

/// People invited to a house's team who haven't answered yet (team only).
final houseInvitesProvider = FutureProvider.family<List<TeamMember>, String>((
  ref,
  orgId,
) async {
  if (ref.watch(personalProvider) == null) return const [];
  final rows = await Supabase.instance.client.rpc<List<dynamic>>(
    'house_team_invites',
    params: {'house': orgId},
  );
  return [
    for (final r in rows)
      TeamMember(
        r['person_id'] as String,
        title: r['title'] as String? ?? '',
        canIssueCredits: r['can_issue_credits'] as bool? ?? false,
      ),
  ];
});

/// Invites someone to a house's team (they join when they accept), or
/// takes them off it or withdraws their invitation (owner only).
Future<void> changeTeam(
  WidgetRef ref,
  String orgId,
  String personId, {
  required bool add,
  String title = '',
  bool canIssue = false,
}) async {
  if (ref.read(personalProvider) != null) {
    final db = Supabase.instance.client;
    if (add) {
      await db.rpc<void>(
        'add_house_member',
        params: {
          'house': orgId,
          'person': personId,
          'member_title': title,
          'can_issue': canIssue,
        },
      );
    } else {
      await db.rpc<void>(
        'remove_house_member',
        params: {'house': orgId, 'person': personId},
      );
    }
  }
  ref.invalidate(houseTeamProvider(orgId));
  ref.invalidate(houseInvitesProvider(orgId));
}

enum CreditState { none, proposed, accepted, correction }

/// Someone attached to a house project. Private to the house and the
/// person; being added is not a credit.
class Association {
  const Association({
    required this.id,
    required this.projectId,
    required this.workingRole,
    required this.department,
    this.personId,
    this.name,
    this.credit = CreditState.none,
    this.creditLine,
    this.correction,
    this.phone,
    this.notMe = false,
  });

  final String id;
  final String projectId;

  /// The number a production added someone by, before they joined.
  final String? phone;

  /// The person with that number said it isn't them.
  final bool notMe;

  /// Null for someone who isn't on Art and Artist yet; see [name].
  final String? personId;
  final String? name;
  final String workingRole;
  final String department;
  final CreditState credit;
  final String? creditLine;

  /// What the person asked to change.
  final String? correction;

  bool get onApp => personId != null;

  Association copyWith({
    CreditState? credit,
    String? creditLine,
    String? workingRole,
    String? personId,
    bool? notMe,
  }) => Association(
    id: id,
    projectId: projectId,
    personId: personId ?? this.personId,
    name: name,
    phone: phone,
    notMe: notMe ?? this.notMe,
    workingRole: workingRole ?? this.workingRole,
    department: department,
    credit: credit ?? this.credit,
    creditLine: creditLine ?? this.creditLine,
    correction: correction,
  );
}

class Associations extends Notifier<List<Association>> {
  int _seq = 0;

  /// Everyone on every project, as the prototype builds them: accepted
  /// credits, people added, proposed credits (one asking for a
  /// correction), and Ravi, added by phone before he joined.
  @override
  List<Association> build() {
    if (ref.watch(personalProvider) case final p?) return p.associations;
    final out = <Association>[];
    var n = 0;
    String id(String project, String person) => 'a-$project-$person-${n++}';
    for (final p in Sample.projects) {
      for (final c in p.credits) {
        out.add(
          Association(
            id: id(p.id, c.personId),
            projectId: p.id,
            personId: c.personId,
            workingRole: c.role,
            department: c.dept,
            credit: CreditState.accepted,
            creditLine: c.role,
          ),
        );
      }
      for (final c in p.added) {
        out.add(
          Association(
            id: id(p.id, c.personId),
            projectId: p.id,
            personId: c.personId,
            workingRole: c.role,
            department: c.dept,
          ),
        );
      }
      for (final (person, role, dept, line, correction)
          in _proposed[p.id] ??
              const <(String, String, String, String, String?)>[]) {
        out.add(
          Association(
            id: id(p.id, person),
            projectId: p.id,
            personId: person,
            workingRole: role,
            department: dept,
            credit: correction == null
                ? CreditState.proposed
                : CreditState.correction,
            creditLine: line,
            correction: correction,
          ),
        );
      }
    }
    out.add(
      const Association(
        id: 'a-neela-pending-ravi',
        projectId: 'neela',
        name: 'Ravi Kumar',
        phone: '9848022334',
        workingRole: 'Assistant Director',
        department: 'Direction',
      ),
    );
    return out;
  }

  /// Credits issued but not accepted yet (`proposed`).
  static const _proposed = {
    'neeliraat': [
      (
        'sameer',
        'Gaffer',
        'Lighting',
        'Gaffer',
        'Chief Lighting Technician, not Gaffer',
      ),
    ],
    'faultlines': [
      (
        'kiran',
        'Additional photography, Episode 6',
        'Camera',
        'DoP, Episode 6 (additional photography)',
        null,
      ),
    ],
  };

  /// Added by this number and not yet claimed (`sI`). Numbers match on
  /// their last ten digits, with or without +91.
  List<Association> waitingFor(String phone) => [
    for (final a in state)
      if (!a.onApp && !a.notMe && a.phone != null && _same(a.phone!, phone)) a,
  ];

  static bool _same(String a, String b) {
    String last10(String s) {
      final d = s.replaceAll(RegExp(r'\D'), '');
      return d.length > 10 ? d.substring(d.length - 10) : d;
    }

    return last10(a) == last10(b);
  }

  /// "Yes, it's me": the record joins the person's projects.
  void claim(String id, String personId) {
    _update(id, (a) => a.copyWith(personId: personId));
    ref.read(dbSyncProvider).answerWaitingRecord(id, mine: true);
  }

  void notMe(String id) {
    _update(id, (a) => a.copyWith(notMe: true));
    ref.read(dbSyncProvider).answerWaitingRecord(id, mine: false);
  }

  List<Association> forProject(String projectId) => [
    for (final a in state)
      if (a.projectId == projectId) a,
  ];

  void add({
    required String projectId,
    String? personId,
    String? name,
    String? phone,
    required String workingRole,
    required String department,
    String? creditLine,
  }) {
    final a = Association(
      id: ref.read(personalProvider) == null ? 'a-new-${++_seq}' : newId(),
      projectId: projectId,
      personId: personId,
      name: name,
      phone: phone,
      workingRole: workingRole,
      department: department,
      credit: creditLine == null ? CreditState.none : CreditState.proposed,
      creditLine: creditLine,
    );
    state = [...state, a];
    ref.read(dbSyncProvider).addAssociation(a);
  }

  void issueCredit(String id, String line) {
    _update(
      id,
      (a) => a.copyWith(credit: CreditState.proposed, creditLine: line),
    );
    ref.read(dbSyncProvider).issueCredit(id, line);
  }

  void remove(String id) {
    state = [
      for (final a in state)
        if (a.id != id) a,
    ];
    ref.read(dbSyncProvider).removeAssociation(id);
  }

  void _update(String id, Association Function(Association) f) =>
      state = [for (final a in state) a.id == id ? f(a) : a];
}

final associationsProvider = NotifierProvider<Associations, List<Association>>(
  Associations.new,
);

/// Roles kept to the house ("Only Konark Pictures") instead of open on
/// the app.
class _PrivateRoles extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref.watch(worldProvider).privateRoles;
  void toggle(String id) {
    final on = !state.contains(id);
    state = on ? {...state, id} : ({...state}..remove(id));
    ref.read(dbSyncProvider).setRolePrivate(id, on);
  }
}

final privateRolesProvider = NotifierProvider<_PrivateRoles, Set<String>>(
  _PrivateRoles.new,
);

/// Closed roles and why.
class _Closed extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => ref.watch(worldProvider).closedRoles;
  void close(String id, String reason) {
    state = {...state, id: reason};
    ref.read(dbSyncProvider).closeRole(id, reason);
  }

  void reopen(String id) {
    state = {...state}..remove(id);
    ref.read(dbSyncProvider).reopenRole(id);
  }
}

final closedRolesProvider = NotifierProvider<_Closed, Map<String, String>>(
  _Closed.new,
);

/// Changes the house made to a role's details.
class RoleEdit {
  const RoleEdit({this.city, this.dates, this.about});

  final String? city;
  final String? dates;
  final String? about;
}

class _RoleEdits extends Notifier<Map<String, RoleEdit>> {
  @override
  Map<String, RoleEdit> build() => const {};
  void set(String id, RoleEdit e) {
    state = {...state, id: e};
    ref.read(dbSyncProvider).editRole(id, e);
  }
}

final roleEditsProvider = NotifierProvider<_RoleEdits, Map<String, RoleEdit>>(
  _RoleEdits.new,
);

/// Interest people sent to the viewer's houses' roles.
class HouseInterests extends Notifier<List<Interest>> {
  /// Konark's seeded interest (`ma.konark`); Teja has since withdrawn.
  @override
  List<Interest> build() =>
      ref.watch(personalProvider)?.houseInterests ??
      const [
        Interest(
          id: 'k1',
          personId: 'vikram',
          opportunityId: 'o-neela-dop',
          note:
              'Shot Monsoon Letters with your team. Araku in the rain is exactly my kind of light.',
          time: '1h',
        ),
        Interest(
          id: 'k2',
          personId: 'anvi',
          opportunityId: 'o-neela-dop',
          note: 'Two features on available light, reel attached to my profile.',
          answers: [
            'ARRI Alexa Mini LF, Sony Venice',
            'The rooftop scene in Kaagaz, on my profile',
            'Yes, free 12–15 Oct',
          ],
          time: '3h',
        ),
        Interest(
          id: 'k3',
          personId: 'raghu',
          opportunityId: 'o-neela-dop',
          time: '6h',
        ),
        Interest(
          id: 'k4',
          personId: 'dev',
          opportunityId: 'o-neela-journalist',
          note: 'Free for the full schedule.',
          time: '1d',
        ),
      ];

  /// Interest since withdrawn (`withdrawn: true`): shown under "No
  /// longer interested", never counted.
  static const withdrawn = [
    Interest(
      id: 'k5',
      personId: 'teja',
      opportunityId: 'o-neela-dop',
      time: '2d',
    ),
  ];

  void dismiss(String id) => state = [
    for (final i in state)
      if (i.id != id) i,
  ];
}

final houseInterestsProvider = NotifierProvider<HouseInterests, List<Interest>>(
  HouseInterests.new,
);

/// House details the viewer edited (about line).
class _HouseEdits extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};
  void setAbout(String orgId, String about) {
    state = {...state, orgId: about};
    ref.read(dbSyncProvider).setHouseAbout(orgId, about);
  }
}

final houseAboutProvider = NotifierProvider<_HouseEdits, Map<String, String>>(
  _HouseEdits.new,
);

/// A house's page as its members edited it (logo, city, about, website).
class HouseEdits extends Notifier<Map<String, Org>> {
  @override
  Map<String, Org> build() => const {};

  void save(Org edited, {Media? newLogo}) {
    state = {...state, edited.id: edited};
    ref
        .read(dbSyncProvider)
        .updateHouse(
          edited.id,
          city: edited.city,
          about: edited.about,
          website: edited.website,
          logo: newLogo,
        );
  }
}

final houseEditsProvider = NotifierProvider<HouseEdits, Map<String, Org>>(
  HouseEdits.new,
);

/// Project details a house changed (stage, logline, public title).
class ProjectEdit {
  const ProjectEdit({
    this.title,
    this.logline,
    this.stage,
    this.media,
    this.releaseDate,
    this.shared,
  });

  final String? title;
  final String? logline;
  final String? stage;
  final Media? media;
  final DateTime? releaseDate;
  final bool? shared;

  ProjectEdit merge(ProjectEdit o) => ProjectEdit(
    title: o.title ?? title,
    logline: o.logline ?? logline,
    stage: o.stage ?? stage,
    media: o.media ?? media,
    releaseDate: o.releaseDate ?? releaseDate,
    shared: o.shared ?? shared,
  );

  Project applyTo(Project p) => p.copyWith(
    title: title,
    logline: logline,
    stage: stage,
    media: media,
    releaseDate: releaseDate,
    shared: shared,
  );
}

class _ProjectEdits extends Notifier<Map<String, ProjectEdit>> {
  @override
  Map<String, ProjectEdit> build() => const {};
  void apply(String id, ProjectEdit e) {
    state = {...state, id: (state[id] ?? const ProjectEdit()).merge(e)};
    ref.read(dbSyncProvider).editProject(id, e);
  }
}

final projectEditsProvider =
    NotifierProvider<_ProjectEdits, Map<String, ProjectEdit>>(
      _ProjectEdits.new,
    );

/// Creates a house from the setup flow; returns its id.
String createHouse(
  WidgetRef ref, {
  required String name,
  required String city,
  required String about,
  required String role,
  List<String> makes = const [],
  String? website,
  Media? document,
  Media? logo,
}) {
  final id =
      'house-${name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-')}';
  ref
      .read(userContentProvider.notifier)
      .addOrg(
        Org(
          id: id,
          name: name,
          city: city,
          about: about,
          verified: false,
          logo: logo,
          website: website ?? '',
        ),
      );
  ref
      .read(membershipsProvider.notifier)
      .add(Membership(id, role, canIssueCredits: false, owner: true));
  ref.read(pendingHousesProvider.notifier).add(id);
  ref.read(dbSyncProvider)
    ..createHouse(
      id,
      name: name,
      city: city,
      about: about,
      title: role,
      makes: makes,
      website: website,
    )
    // What shows the house is real, for Art and Artist to check.
    ..submitVerification(id, document: document, link: website);
  if (logo != null) ref.read(dbSyncProvider).updateHouse(id, logo: logo);
  return id;
}
