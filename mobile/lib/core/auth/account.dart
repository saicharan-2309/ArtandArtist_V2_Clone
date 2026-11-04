import '../../features/settings/legal.dart' show legalVersion;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The Terms everyone must have agreed to (legal.dart shows the same).
const currentTermsVersion = legalVersion;

/// Who a Clerk sign-in is in the database (`ensure_account`).
class AccountInfo {
  const AccountInfo({
    required this.personId,
    required this.onboarded,
    required this.linked,
    required this.termsCurrent,
  });

  /// Agreed to [currentTermsVersion]; otherwise "We've updated our Terms".
  final bool termsCurrent;

  final String personId;

  /// Finished the set-up steps; false for someone who just signed up.
  final bool onboarded;

  /// This sign-in just claimed a waiting profile (a sample account).
  final bool linked;
}

/// What the set-up steps save (`createPerson`).
class Onboarding {
  const Onboarding({
    required this.name,
    required this.headline,
    required this.craft,
    required this.otherCrafts,
    required this.city,
    required this.languages,
    required this.intents,
    required this.openToWork,
    required this.availableFrom,
    required this.openToTravel,
    required this.workWhere,
    required this.productEmails,
    this.photoPath,
    this.workPaths = const [],
  });

  final String name;
  final String headline;
  final String craft;
  final List<String> otherCrafts;
  final String city;
  final List<String> languages;
  final Set<String> intents;
  final bool openToWork;

  /// Null means "from now".
  final DateTime? availableFrom;
  final bool openToTravel;
  final String workWhere;
  final bool productEmails;

  /// Their photo and work samples, already uploaded.
  final String? photoPath;
  final List<String> workPaths;
}

/// Reads and writes the signed-in person's account. Every call carries the
/// Clerk session token, so the database's access rules apply.
class AccountRepository {
  SupabaseClient get _db => Supabase.instance.client;

  /// Creates the account on first sign-in and finds or creates the person.
  Future<AccountInfo> ensure({String? name}) async {
    // Signing in within 30 days of deleting brings the account back.
    await _db.rpc<void>('restore_account');
    final rows = await _db.rpc<List<dynamic>>(
      'ensure_account',
      params: {'display_name': name},
    );
    final r = rows.first as Map<String, dynamic>;
    final personId = r['person_id'] as String;
    await syncPhone();
    // All three documents at the current version, or they're asked again.
    final agreed = await _db
        .from('consents')
        .select('document')
        .eq('person_id', personId)
        .inFilter('document', const ['terms', 'privacy', 'guidelines'])
        .eq('version', currentTermsVersion);
    return AccountInfo(
      personId: personId,
      onboarded: r['onboarded'] as bool,
      linked: r['linked'] as bool,
      termsCurrent: agreed.length == 3,
    );
  }

  /// Records the mobile number Clerk verified (from the session token);
  /// null until the token carries one.
  Future<String?> syncPhone() async {
    try {
      return await _db.rpc<String?>('sync_verified_phone');
    } catch (_) {
      return null;
    }
  }

  /// "Agree and continue" on the updated Terms: the documents are updated
  /// together, so it's agreement to all three.
  Future<void> agreeToTerms(String personId) => _db.from('consents').upsert([
    for (final doc in const ['terms', 'privacy', 'guidelines'])
      {'person_id': personId, 'document': doc, 'version': currentTermsVersion},
  ], ignoreDuplicates: true);

  /// "Deactivate and delete": hidden now, deleted after 30 days.
  Future<void> requestDeletion() => _db.rpc<void>('request_account_deletion');

  /// Saves the set-up steps, the agreements made on the way, and the
  /// product-email choice.
  Future<void> completeOnboarding(String personId, Onboarding o) async {
    final from = o.availableFrom;
    await _db
        .from('people')
        .update({
          'name': o.name,
          'headline': o.headline,
          'craft': o.craft,
          'other_crafts': o.otherCrafts,
          'city': o.city,
          'languages': o.languages,
          'intents': o.intents.toList(),
          'open_to_work': o.openToWork,
          'available_from': from == null
              ? null
              : '${from.year.toString().padLeft(4, '0')}-'
                    '${from.month.toString().padLeft(2, '0')}-'
                    '${from.day.toString().padLeft(2, '0')}',
          'open_to_travel': o.openToTravel,
          'work_where': o.workWhere,
          'photo_path': ?o.photoPath,
          if (o.workPaths.isNotEmpty)
            'work_images': [
              for (final p in o.workPaths)
                {'path': p, 'caption': '', 'x': 0, 'y': 0},
            ],
          'onboarded_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', personId);
    await _db.from('consents').upsert([
      for (final (doc, version) in const [
        ('terms', currentTermsVersion),
        ('privacy', legalVersion),
        ('guidelines', legalVersion),
        ('age', 'confirmed'),
      ])
        {'person_id': personId, 'document': doc, 'version': version},
    ], ignoreDuplicates: true);
    await _db.from('person_settings').upsert({
      'person_id': personId,
      'product_emails': o.productEmails,
    });
  }
}

/// The person signed in through Clerk; null in sample mode.
class SignedInPerson extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? id) => state = id;
}

final signedInPersonProvider = NotifierProvider<SignedInPerson, String?>(
  SignedInPerson.new,
);

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(),
);

/// The account for a Clerk user id; refreshed after set-up finishes.
final accountInfoProvider = FutureProvider.family<AccountInfo, String>(
  (ref, clerkUserId) => ref.read(accountRepositoryProvider).ensure(),
);
