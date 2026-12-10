import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samay/core/providers/auth_provider.dart';
import 'package:samay/core/router/auth_guard.dart';
import 'package:samay/core/router/route_paths.dart';
import 'package:samay/core/utils/input_sanitizer.dart';

/// Regression tests for the boot/auth gate.
///
/// Contract pinned:
///   loading            → the auth welcome (never the deck)
///   no session         → welcome (/sign-in), /sign-up or the guest consent
///   session, no profile→ onboarding (consent creates the profile)
///   onboarded          → deck; auth/consent screens bounce to the deck
///   real + placeholder → the one-time username chooser
void main() {
  const loading = AsyncLoading<AuthState>();
  const noSession = AsyncData(AuthState());
  const credentialedNoProfile =
      AsyncData(AuthState(authenticated: true, hasProfile: false));
  const guest =
      AsyncData(AuthState(authenticated: true, hasProfile: true, isGuest: true));
  const account = AsyncData(
    AuthState(
      authenticated: true,
      hasProfile: true,
      username: 'daerean',
    ),
  );
  const needsUsername = AsyncData(
    AuthState(
      authenticated: true,
      hasProfile: true,
      username: 'invitado-0042',
      needsUsername: true,
    ),
  );
  const banned = AsyncData(
    AuthState(authenticated: true, hasProfile: true, banned: true),
  );

  String? go(AsyncValue<AuthState> auth, String location) =>
      consentRedirect(auth: auth, location: location);

  group('loading — nothing may be interactive', () {
    test('a cold start on the deck is held at the auth welcome', () {
      expect(go(loading, RoutePaths.gamesHome), RoutePaths.signIn);
    });

    test('the auth screens stay reachable while loading', () {
      expect(go(loading, RoutePaths.signIn), isNull);
      expect(go(loading, RoutePaths.signUp), isNull);
    });

    test('the guest consent stays reachable while loading', () {
      expect(go(loading, RoutePaths.onboarding), isNull);
    });

    test('a deep link into a game is held at the welcome', () {
      expect(
        go(loading, RoutePaths.localLobby('truth_dare')),
        RoutePaths.signIn,
      );
    });
  });

  group('no session — welcome first', () {
    test('the deck redirects to the welcome', () {
      expect(go(noSession, RoutePaths.gamesHome), RoutePaths.signIn);
    });

    test('login/sign-up and the guest consent are reachable', () {
      expect(go(noSession, RoutePaths.signIn), isNull);
      expect(go(noSession, RoutePaths.signUp), isNull);
      expect(go(noSession, RoutePaths.onboarding), isNull);
      expect(go(noSession, RoutePaths.onboardingDeclined), isNull);
    });

    test('a deep link into a game lands on the welcome', () {
      expect(
        go(noSession, RoutePaths.localLobby('truth_dare')),
        RoutePaths.signIn,
      );
    });
  });

  group('session without a profile — consent first', () {
    test('the deck redirects to onboarding', () {
      expect(
        go(credentialedNoProfile, RoutePaths.gamesHome),
        RoutePaths.onboarding,
      );
    });

    test('the auth screens redirect to onboarding', () {
      expect(
        go(credentialedNoProfile, RoutePaths.signIn),
        RoutePaths.onboarding,
      );
    });

    test('onboarding is reachable', () {
      expect(go(credentialedNoProfile, RoutePaths.onboarding), isNull);
    });
  });

  group('onboarded', () {
    test('the deck is reachable', () {
      expect(go(guest, RoutePaths.gamesHome), isNull);
      expect(go(account, RoutePaths.gamesHome), isNull);
    });

    test('onboarding bounces to the deck', () {
      expect(go(guest, RoutePaths.onboarding), RoutePaths.gamesHome);
      expect(go(account, RoutePaths.onboarding), RoutePaths.gamesHome);
    });

    test('a guest may open the login/register screens to upgrade', () {
      expect(go(guest, RoutePaths.signIn), isNull);
      expect(go(guest, RoutePaths.signUp), isNull);
    });

    test('a real account bounces off the login/register screens', () {
      expect(go(account, RoutePaths.signIn), RoutePaths.gamesHome);
      expect(go(account, RoutePaths.signUp), RoutePaths.gamesHome);
    });
  });

  group('real account on the generated guest handle', () {
    test('every surface redirects to the username chooser', () {
      expect(go(needsUsername, RoutePaths.gamesHome), RoutePaths.chooseUsername);
      expect(go(needsUsername, RoutePaths.profile), RoutePaths.chooseUsername);
    });

    test('the chooser itself is reachable', () {
      expect(go(needsUsername, RoutePaths.chooseUsername), isNull);
    });

    test('a guest is never sent to the chooser', () {
      expect(go(guest, RoutePaths.chooseUsername), RoutePaths.gamesHome);
    });
  });

  group('banned — confined to the compliance surfaces', () {
    test('the deck redirects to /banned', () {
      expect(go(banned, RoutePaths.gamesHome), RoutePaths.banned);
    });

    test('/banned and /appeals stay reachable', () {
      expect(go(banned, RoutePaths.banned), isNull);
      expect(go(banned, RoutePaths.appeals), isNull);
    });
  });

  group('placeholder username detection', () {
    test('matches the generated guest handle only', () {
      expect(InputSanitizer.isPlaceholderUsername('invitado-0042'), isTrue);
      expect(InputSanitizer.isPlaceholderUsername('Invitado-0042'), isTrue);
      expect(InputSanitizer.isPlaceholderUsername('invitado-42'), isFalse);
      expect(InputSanitizer.isPlaceholderUsername('daerean'), isFalse);
      expect(InputSanitizer.isPlaceholderUsername(null), isFalse);
    });
  });
}
