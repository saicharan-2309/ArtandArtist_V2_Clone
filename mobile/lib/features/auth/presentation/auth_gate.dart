import '../../../data/e2e/keys.dart';
import '../../e2e/message_backup.dart';
import '../../e2e/open_messages.dart';
import '../../../data/push.dart';
import '../../../data/live.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/account.dart';
import '../../../core/auth/clerk_token_bridge.dart';
import '../../../core/config/env.dart';
import '../../../core/session.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../data/sample_data.dart';
import '../../../data/personal.dart';
import '../../../data/world.dart';
import '../../entry/entry_flow.dart';
import '../../entry/entry_state.dart';
import '../../settings/policy_update.dart';

/// Decides what the app shows: the entry flow when signed out, the set-up
/// steps for someone who just signed up, and [child] once they're in.
///
/// With Clerk configured, sign-in is real and the account comes from the
/// database. Without a key (front-end work with sample data) the entry
/// flow stands in for sign-up until finished.
class AuthGate extends ConsumerWidget {
  const AuthGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!Env.clerkConfigured) {
      if (ref.watch(onboardedProvider)) return child;
      return EntryFlow(
        skipIntro: ref.read(onboardedProvider.notifier).introSeen,
      );
    }

    final bridge = ref.watch(clerkTokenBridgeProvider);
    return ClerkAuthBuilder(
      signedInBuilder: (context, auth) {
        bridge.attach(auth);
        return _SignedIn(auth: auth, child: child);
      },
      signedOutBuilder: (context, auth) {
        bridge.attach(auth);
        // Signed out: the next sign-in starts from the base sample.
        if (Sample.viewerId != 'kiran') {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => AppSession.switchTo('kiran'),
          );
        }
        return EntryFlow(
          auth: auth,
          skipIntro: ref.read(onboardedProvider.notifier).introSeen,
        );
      },
    );
  }
}

/// The sample people a sign-in can be, and who they start acting as.
const _sampleStarts = {'kiran': 'self', 'aditi': 'konark', 'tara': 'self'};

class _SignedIn extends ConsumerWidget {
  const _SignedIn({required this.auth, required this.child});

  final ClerkAuthState auth;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = auth.user!.id;
    final account = ref.watch(accountInfoProvider(userId));
    return account.when(
      loading: () => const _Waiting(),
      error: (e, _) => _Failed(
        onRetry: () => ref.invalidate(accountInfoProvider(userId)),
        onSignOut: auth.signOut,
      ),
      data: (a) {
        // The app becomes this person: their seeds, their acting identity.
        if (Sample.viewerId != a.personId) {
          final sample = _sampleStarts[a.personId];
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => AppSession.switchTo(
              a.personId,
              acting: sample ?? 'self',
              toast: sample == null
                  ? null
                  : 'Welcome back, ${_firstName(a.personId)}',
            ),
          );
          return const _Waiting();
        }
        // Their message key first: a phone without it gets it from their
        // other phone or the backup before anything is read.
        final keys = ref.watch(messageKeysProvider(a.personId));
        if (keys.hasError) {
          return _Failed(
            onRetry: () => ref.invalidate(messageKeysProvider(a.personId)),
            onSignOut: auth.signOut,
          );
        }
        switch (keys.value) {
          case null:
            return const _Waiting();
          case KeyState.link:
            return OpenMessagesScreen(
              personId: a.personId,
              onDone: () => ref.invalidate(messageKeysProvider(a.personId)),
            );
          case KeyState.ready:
        }
        // Their view of the database (the access rules decide what's in it).
        // Shared data, and what's theirs (chats, notifications, interest).
        final loaded = ref.watch(dbWorldProvider(a.personId));
        final own = ref.watch(dbPersonalProvider(a.personId));
        if (loaded.hasError || own.hasError) {
          return _Failed(
            onRetry: () {
              ref.invalidate(dbWorldProvider(a.personId));
              ref.invalidate(dbPersonalProvider(a.personId));
            },
            onSignOut: auth.signOut,
          );
        }
        final personal = own.value;
        return loaded.when(
          loading: () => const _Waiting(),
          error: (e, _) => const _Waiting(),
          data: (world) {
            if (personal == null) return const _Waiting();
            // The loaded world is a starting point: pages and lookups are
            // merged into it afterwards, so compare with what was loaded.
            ref.watch(worldProvider);
            if (!identical(ref.read(worldProvider.notifier).loaded, world) ||
                !identical(ref.watch(personalProvider), personal)) {
              // A refresh of someone already in: swap the data underneath.
              final already =
                  ref.read(personalProvider)?.personId == a.personId;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                ref.read(worldProvider.notifier).setLoaded(world);
                ref.read(personalProvider.notifier).set(personal);
                _prefetch(ref, personal);
                ref.read(signedInPersonProvider.notifier).set(a.personId);
                // Agreed to older Terms: ask again before anything else.
                if (!already && a.onboarded && !a.termsCurrent) {
                  ref.read(policyUpdateProvider.notifier).show();
                }
              });
              if (!already) return const _Waiting();
            }
            ref.watch(liveUpdatesProvider(a.personId));
            // Another of their phones asking for the message key.
            ref.listen(keyLinksProvider(a.personId), (_, next) {
              for (final link in next.value ?? const <KeyLink>[]) {
                if (_askedAbout.add(link.id)) {
                  showLinkApprovalSheet(context, link);
                  break;
                }
              }
            });
            // A key made on this phone: offer to back it up, once.
            if (MessageKeys.offerBackup) {
              MessageKeys.offerBackup = false;
              // After Android's notification question, not on top of it.
              Push.asked.then((_) {
                if (context.mounted) showBackupSheet(context, first: true);
              });
            }
            ref.watch(pushRegistrationProvider(a.personId));
            if (!a.onboarded) {
              return EntryFlow(
                auth: auth,
                personId: a.personId,
                onFinished: () {
                  ref.invalidate(dbWorldProvider(a.personId));
                  ref.invalidate(dbPersonalProvider(a.personId));
                  ref.invalidate(accountInfoProvider(userId));
                },
              );
            }
            return child;
          },
        );
      },
    );
  }

  /// Requests from other phones already put to the person.
  static final _askedAbout = <String>{};

  static String _firstName(String personId) =>
      Sample.people.firstWhere((p) => p.id == personId).name.split(' ').first;
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.bg,
    child: Center(
      child: SizedBox.square(
        dimension: 28,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: AppColors.text2,
        ),
      ),
    ),
  );
}

class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry, required this.onSignOut});

  final VoidCallback onRetry;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              "We couldn't load your account",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: AppColors.text2),
            ),
            const SizedBox(height: 24),
            AppButton('Try again', size: ButtonSize.l, onTap: onRetry),
            const SizedBox(height: 8),
            AppButton(
              'Sign out',
              size: ButtonSize.l,
              variant: ButtonVariant.plain,
              onTap: onSignOut,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Whether this phone can read [personId]'s messages yet (see
/// [MessageKeys.prepare]).
final messageKeysProvider = FutureProvider.family<KeyState, String>(
  (ref, personId) => MessageKeys.prepare(personId),
);

/// [personId]'s other phones waiting for this one to let them read. Live
/// updates and coming back to the app ask again.
final keyLinksProvider = FutureProvider.autoDispose
    .family<List<KeyLink>, String>((ref, personId) async {
      try {
        return await MessageKeys.pendingLinks();
      } catch (_) {
        return const [];
      }
    });

/// What the person's own data points to (saved items, roles they showed
/// interest in, events they asked to attend, projects they're on), so
/// lists that show only what's loaded aren't missing any. The rest loads
/// when a screen asks for it.
void _prefetch(WidgetRef ref, Personal p) {
  final world = ref.read(worldProvider.notifier);
  for (final id in p.saved) {
    world.want(null, id);
  }
  for (final id in [...p.interestsSent.keys, ...p.withdrawnSent]) {
    world.want(WorldKind.roles, id);
  }
  for (final i in [...p.interestsReceived, ...p.houseInterests]) {
    world.want(WorldKind.roles, i.opportunityId);
    world.want(WorldKind.people, i.personId);
  }
  for (final r in p.eventRequests) {
    world.want(WorldKind.events, r.eventId);
  }
  for (final a in p.associations) {
    world.want(WorldKind.projects, a.projectId);
  }
}
