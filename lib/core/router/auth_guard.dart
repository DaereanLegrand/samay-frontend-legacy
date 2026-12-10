import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:samay/core/providers/auth_provider.dart';
import 'package:samay/core/router/route_paths.dart';

/// The routing decision, as a pure function of (auth state, location).
///
/// Split out from [AuthGuard] so it can be tested without a GoRouter,
/// Supabase or a BuildContext.
///
/// The funnel:
///
///   still loading              → the auth welcome (never the deck)
///   banned                     → /banned (+ appeals only)
///   no session                 → /sign-in (welcome), /sign-up or the guest
///                                consent (/onboarding)
///   session, no profile        → /onboarding  (consent creates the profile)
///   session + profile          → deck, EXCEPT a real account still on the
///                                auto-generated username → /choose-username
///
/// A guest session (authenticated anonymous) is a real session + profile, so it
/// goes straight to the deck after its consent was accepted.
String? consentRedirect({
  required AsyncValue<AuthState> auth,
  required String location,
}) {
  const authScreens = {RoutePaths.signIn, RoutePaths.signUp};
  const consentScreens = {RoutePaths.onboarding, RoutePaths.onboardingDeclined};

  // Still resolving the session. Returning null on the requested route would
  // paint the deck on a cold start, so hold at the auth welcome until the probe
  // resolves (the boot cover hides it while loading).
  if (auth.isLoading) {
    return authScreens.contains(location) || consentScreens.contains(location)
        ? null
        : RoutePaths.signIn;
  }

  final data = auth.valueOrNull;

  // A banned account is confined to the ban screen.
  if (data != null && data.banned) {
    final allowedWhileBanned =
        location == RoutePaths.banned || location == RoutePaths.appeals;
    return allowedWhileBanned ? null : RoutePaths.banned;
  }

  final hasSession = data != null && data.authenticated;

  if (!hasSession) {
    // The login/sign-up surfaces (and the guest consent they can lead to) are
    // the only reachable ones; everything else lands on the welcome.
    final allowed = authScreens.contains(location) ||
        consentScreens.contains(location);
    return allowed ? null : RoutePaths.signIn;
  }

  if (!data.hasProfile) {
    // Authenticated but no profile yet (new provider/email account): the
    // consent gate creates it.
    return consentScreens.contains(location) ? null : RoutePaths.onboarding;
  }

  // A real account still carrying the generated guest handle must choose a
  // username once before anything else.
  if (data.needsUsername) {
    return location == RoutePaths.chooseUsername
        ? null
        : RoutePaths.chooseUsername;
  }
  if (location == RoutePaths.chooseUsername) return RoutePaths.gamesHome;

  // Consent has nothing left to do once onboarded.
  if (consentScreens.contains(location)) return RoutePaths.gamesHome;

  // A real account must not see the login/register screens; a GUEST may (they
  // are the account-upgrade flow launched from the menu).
  if (authScreens.contains(location) && !data.isGuest) {
    return RoutePaths.gamesHome;
  }

  return null;
}

/// Routing gate. Thin adapter: reads the auth provider and delegates the
/// decision to [consentRedirect].
class AuthGuard {
  final Ref ref;

  AuthGuard(this.ref);

  FutureOr<String?> call(BuildContext context, GoRouterState state) {
    return consentRedirect(
      auth: ref.read(authStateProvider),
      location: state.matchedLocation,
    );
  }
}
