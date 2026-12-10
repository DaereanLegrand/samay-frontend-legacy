import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/extensions/error_mapper.dart';
import 'package:samay/core/providers/auth_provider.dart';
import 'package:samay/core/providers/service_providers.dart';
import 'package:samay/core/router/route_paths.dart';
import 'package:samay/core/utils/input_sanitizer.dart';
import 'package:samay/features/profile/providers/profile_providers.dart';
import 'package:samay/l10n/app_localizations.dart';
import 'package:samay/shared/widgets/v_button.dart';
import 'package:samay/shared/widgets/v_display_text.dart';
import 'package:samay/shared/widgets/v_header_bar.dart';
import 'package:samay/shared/widgets/v_input.dart';
import 'package:samay/core/theme/app_palette_context.dart';

/// One-time username chooser, shown by the router exactly once: when a guest
/// becomes a real account while still carrying the generated `invitado-NNNN`
/// handle. The server accepts this write only in that window.
class ChooseUsernameScreen extends ConsumerStatefulWidget {
  const ChooseUsernameScreen({super.key});

  @override
  ConsumerState<ChooseUsernameScreen> createState() =>
      _ChooseUsernameScreenState();
}

class _ChooseUsernameScreenState extends ConsumerState<ChooseUsernameScreen> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final username = InputSanitizer.sanitizeUsername(_controller.text);
    if (username.length < InputSanitizer.usernameMinLength ||
        InputSanitizer.isPlaceholderUsername(username)) {
      setState(() => _error = l10n.authUsernameInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(userServiceProvider).updateUsername(username);
      ref.invalidate(myProfileProvider);
      // Mark the state without a reload (a reload would flash the welcome).
      ref.read(authStateProvider.notifier).markUsernameSet(username);
      if (!mounted) return;
      context.go(RoutePaths.gamesHome);
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString().toLowerCase();
      setState(() {
        _error = raw.contains('uso') || raw.contains('taken')
            ? l10n.authUsernameTaken
            : e.toAppError().message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.palette.background,
      // No back arrow: the router holds the user here until a username is set.
      body: VHeaderBar(
        showBack: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: AppSpacing.xxl),
                      VDisplayText(
                        text: l10n.authChooseUsernameTitle,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        l10n.authChooseUsernameBody,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.palette.mutedForeground,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      VInput(
                        controller: _controller,
                        label: l10n.authUsernameLabel,
                        errorText: _error,
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      VButton.dark(
                        label: l10n.authUsernameSave,
                        loading: _busy,
                        onPressed: _save,
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
