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

/// Email + password registration, or the same provider controls as login.
///
/// A guest is upgraded in place (`updateUser`) so its uid — and therefore its
/// username, friends and groups — is kept when it becomes a full account. With
/// no session the provider controls create/sign in a provider account instead.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _busy = false;
  String? _emailError;
  String? _passwordError;
  String? _confirmError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  bool get _hasSession =>
      ref.read(authStateProvider).valueOrNull?.authenticated ?? false;

  bool _isStrongPassword(String value) =>
      value.length >= 8 && RegExp(r'[0-9]').hasMatch(value);

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      final auth = ref.read(authStateProvider).valueOrNull;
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

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmController.text;

    final emailError = form_validators.compose([
      (v) =>
          form_validators.requiredValidator(v, message: l10n.authFieldRequired),
      (v) =>
          form_validators.emailValidator(v, message: l10n.errorsInvalidEmail),
    ])(email);
    final passwordError = password.isEmpty
        ? l10n.authFieldRequired
        : !_isStrongPassword(password)
        ? l10n.authPasswordTooWeak
        : null;
    final confirmError = confirm.isEmpty
        ? l10n.authFieldRequired
        : password != confirm
        ? l10n.authPasswordsDontMatch
        : null;
    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
      _confirmError = confirmError;
    });
    if (emailError != null ||
        passwordError != null ||
        confirmError != null) {
      return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(authStateProvider.notifier)
          .linkEmailPassword(email, password);
      if (!mounted) return;
      // With confirmations enabled the address is pending; the snackbar tells
      // the user to check their inbox. The uid/profile is already preserved.
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.authConfirmEmailSent)));
      context.go(RoutePaths.gamesHome);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toAppError().message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(authStateProvider.notifier);
    return AuthFormScaffold(
      title: l10n.authCreateYourAccount,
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
          label: l10n.authPasswordWithRequirements,
          obscureText: true,
          errorText: _passwordError,
          onChanged: (_) {
            if (_passwordError != null) {
              setState(() => _passwordError = null);
            }
          },
        ),
        const SizedBox(height: AppSpacing.md),
        VInput(
          controller: _confirmController,
          label: l10n.commonConfirmPassword,
          obscureText: true,
          errorText: _confirmError,
          onChanged: (_) {
            if (_confirmError != null) {
              setState(() => _confirmError = null);
            }
          },
        ),
        const SizedBox(height: AppSpacing.xl),
        VButton.dark(
          label: l10n.authRegister,
          loading: _busy,
          onPressed: _submit,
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
      ],
    );
  }
}
