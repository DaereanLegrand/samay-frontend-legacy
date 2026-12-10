import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/extensions/error_mapper.dart';
import 'package:samay/core/providers/auth_provider.dart';
import 'package:samay/core/router/route_paths.dart';
import 'package:samay/core/utils/form_validators.dart' as form_validators;
import 'package:samay/features/auth/widgets/auth_form_scaffold.dart';
import 'package:samay/l10n/app_localizations.dart';
import 'package:samay/shared/widgets/social_auth_buttons.dart';
import 'package:samay/shared/widgets/v_button.dart';
import 'package:samay/shared/widgets/v_input.dart';
import 'package:samay/core/theme/app_palette_context.dart';

/// Email + password login, plus the optional provider upgrade.
///
/// As the app's first screen (no session) it also offers the guest path. A
/// guest that opens it from the menu uses the same form to upgrade in place.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  String? _emailError;
  String? _passwordError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// True when a session already exists (guest reached this screen from the
  /// menu). No session means this is the app's first screen.
  bool get _hasSession =>
      ref.read(authStateProvider).valueOrNull?.authenticated ?? false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      final auth = ref.read(authStateProvider).valueOrNull;
      // The router decides: a profile-less account goes to the consent gate,
      // a real account still on the guest handle goes to the username chooser.
      if (auth?.authenticated == true) {
        context.go(RoutePaths.gamesHome);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toAppError().message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final emailError = form_validators.compose([
      (v) =>
          form_validators.requiredValidator(v, message: l10n.authFieldRequired),
      (v) =>
          form_validators.emailValidator(v, message: l10n.errorsInvalidEmail),
    ])(email);
    final passwordError = form_validators.requiredValidator(
      password,
      message: l10n.authFieldRequired,
    );
    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
    });
    if (emailError != null || passwordError != null) return;

    setState(() => _busy = true);
    try {
      await ref.read(authStateProvider.notifier).signIn(email, password);
      if (!mounted) return;
      final auth = ref.read(authStateProvider).valueOrNull;
      if (auth?.authenticated == true) {
        context.go(RoutePaths.gamesHome);
        return;
      }
      setState(() => _busy = false);
      final error = ref.read(authStateProvider).error;
      final message = error == null
          ? l10n.authUnknownLoginError
          : error.toAppError().message;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toAppError().message)),
      );
    }
  }

  Future<void> _forgotPassword() async {
    final l10n = AppLocalizations.of(context);
    final email = _emailController.text.trim();
    final emailError = form_validators.emailValidator(
      email,
      message: l10n.errorsInvalidEmail,
    );
    if (emailError != null) {
      setState(() => _emailError = emailError);
      return;
    }
    try {
      await ref.read(authStateProvider.notifier).sendPasswordReset(email);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.authPasswordResetSent)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toAppError().message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // First screen (no session): offer the guest path under the providers.
    // A guest that opened this as an upgrade never sees it.
    final firstScreen =
        !(ref.watch(authStateProvider).valueOrNull?.authenticated ?? false);
    final notifier = ref.read(authStateProvider.notifier);
    return AuthFormScaffold(
      title: l10n.authSignInTitle,
      children: [
        VInput(
          controller: _emailController,
          label: l10n.commonEmail,
          keyboardType: TextInputType.emailAddress,
          errorText: _emailError,
          onChanged: (_) {
            if (_emailError != null) {
              setState(() => _emailError = null);
            }
          },
        ),
        const SizedBox(height: AppSpacing.md),
        VInput(
          controller: _passwordController,
          label: l10n.commonPassword,
          obscureText: true,
          errorText: _passwordError,
          onChanged: (_) {
            if (_passwordError != null) {
              setState(() => _passwordError = null);
            }
          },
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _busy ? null : _forgotPassword,
            child: Text(
              l10n.authForgotPassword,
              style: TextStyle(color: context.palette.mutedForeground),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        VButton.dark(
          label: l10n.commonSignIn,
          loading: _busy,
          onPressed: _login,
        ),
        // Directly under the primary action, as requested.
        TextButton(
          onPressed: _busy ? null : () => context.push(RoutePaths.signUp),
          child: Text(
            l10n.commonCreateAccount,
            style: TextStyle(color: context.palette.mutedForeground),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(child: Divider(color: context.palette.hairline)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text(
                l10n.authOrDivider,
                style: TextStyle(color: context.palette.mutedForeground),
              ),
            ),
            Expanded(child: Divider(color: context.palette.hairline)),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        SocialAuthButtons(
          busy: _busy,
          appleLabel: l10n.authContinueWithApple,
          googleLabel: l10n.authContinueWithGoogle,
          onApple: () => _run(
            _hasSession ? notifier.linkWithApple : notifier.signInWithApple,
          ),
          onGoogle: () => _run(
            _hasSession ? notifier.linkWithGoogle : notifier.signInWithGoogle,
          ),
        ),
        if (firstScreen) ...[
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: _busy
                ? null
                : () => context.push(RoutePaths.onboarding),
            child: Text(
              l10n.authContinueAsGuest,
              style: TextStyle(
                fontSize: 13,
                color: context.palette.mutedForeground,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
