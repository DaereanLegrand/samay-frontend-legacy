import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:samay/core/design_tokens/app_icon_sizes.dart';
import 'package:samay/core/design_tokens/app_radius.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/providers/auth_provider.dart';
import 'package:samay/core/router/page_insets.dart';
import 'package:samay/core/router/route_paths.dart';
import 'package:samay/core/theme/app_palette_context.dart';
import 'package:samay/features/friends/providers/friends_providers.dart';
import 'package:samay/features/minigames/logic/minigame_type.dart';
import 'package:samay/features/minigames/widgets/games_deck.dart';
import 'package:samay/features/notifications/providers/notifications_providers.dart';
import 'package:samay/l10n/app_localizations.dart';
import 'package:samay/shared/widgets/v_count_badge.dart';
import 'package:samay/shared/widgets/v_header_bar.dart';

/// The slim app's only root: the games deck.
///
/// The vertical, finger-tracked deck ([GamesDeck]): the current game is the
/// centred card, the previous one sits behind and below and the next behind and
/// above. Dragging vertically cycles the circular deck; tapping the centred
/// card opens that game. The header menu is the single entry point to the
/// non-game surfaces (social, packs, notifications, profile, settings,
/// optional sign-in).
class GamesHomeScreen extends ConsumerWidget {
  const GamesHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final statusTop = MediaQuery.paddingOf(context).top;
    // The header's total height (status inset + outer pads + title band): the
    // deck reserves it at the top so the centred card keeps its position, while
    // the header itself is painted ON TOP of the deck in the Stack below.
    final headerTotal = statusTop + VHeaderMetrics.barOuterHeight(statusTop);

    return Scaffold(
      backgroundColor: context.palette.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.only(top: headerTotal),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  AppSpacing.lg,
                  AppSpacing.screenHorizontal,
                  pageBottomInset(context),
                ),
                child: GamesDeck(
                  games: MinigameType.values,
                  // The game page was a multi-device landing surface; with
                  // multiplayer removed, tapping the card and pressing play
                  // both start the pass-the-phone lobby.
                  onOpen: (type) =>
                      context.push(RoutePaths.localLobby(type.value)),
                  onPlay: (type) =>
                      context.push(RoutePaths.localLobby(type.value)),
                ),
              ),
            ),
          ),
          // The header never paints glass here, so without a backdrop the card
          // that overflows upward showed through the title — on a phone the
          // deck's repeating name strip landed straight on the word. A scrim
          // over exactly the reserved band (fading out just below it) hides the
          // card there and keeps the flat page colour.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: headerTotal + AppSpacing.xl,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      context.palette.background,
                      context.palette.background,
                      context.palette.background.withValues(alpha: 0),
                    ],
                    stops: const [0, 0.78, 1],
                  ),
                ),
              ),
            ),
          ),
          // Painted AFTER the deck and the scrim: any card that overflows
          // upward is hidden behind the title instead of covering it.
          Align(
            alignment: Alignment.topCenter,
            child: VHeaderBar(
              title: l10n.welcomeSamay,
              showBack: false,
              actions: const [_GamesMenuButton()],
            ),
          ),
        ],
      ),
    );
  }
}

/// The single entry point to every kept non-game surface.
class _GamesMenuButton extends ConsumerWidget {
  const _GamesMenuButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingCountsProvider);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          icon: const Icon(Icons.menu),
          tooltip: MaterialLocalizations.of(context).showMenuTooltip,
          onPressed: () => _showMenu(context, ref),
        ),
        if (pending > 0)
          Positioned(
            right: 4,
            top: 4,
            child: IgnorePointer(child: VCountBadge(count: pending)),
          ),
      ],
    );
  }

  Future<void> _showMenu(BuildContext context, WidgetRef ref) async {
    final route = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _GamesMenuSheet(),
    );
    if (route == null || !context.mounted) return;
    if (route == _kMenuSignOut) {
      await _confirmSignOut(context, ref);
      return;
    }
    context.push(route);
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.profileSignOutQuestion),
        content: Text(l10n.profileSignOutBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.profileSignOut),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(authStateProvider.notifier).signOut();
    if (context.mounted) context.go(RoutePaths.signIn);
  }
}

/// Sentinel returned by the sheet for the sign-out tag (not a route).
const String _kMenuSignOut = '__sign_out__';

/// How many tags share a row in the menu sheet.
const int _kMenuColumns = 3;

class _GamesMenuSheet extends ConsumerWidget {
  const _GamesMenuSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isGuest = ref.watch(authStateProvider).valueOrNull?.isGuest ?? false;
    final pending = ref.watch(pendingCountsProvider);
    final unread = ref.watch(unreadCountProvider);

    // Order is product-fixed: social, notis, perfil, paquetes, ajustes, then
    // the account action (sign in for a guest, sign out for a real account).
    final tags = <_MenuTagData>[
      _MenuTagData(
        icon: Icons.group_outlined,
        label: l10n.menuSocial,
        route: RoutePaths.social,
        badge: pending,
      ),
      _MenuTagData(
        icon: Icons.notifications_outlined,
        label: l10n.menuNotifications,
        route: RoutePaths.notifications,
        badge: unread,
      ),
      _MenuTagData(
        icon: Icons.person_outline,
        label: l10n.menuProfile,
        route: RoutePaths.profile,
      ),
      _MenuTagData(
        icon: Icons.style_outlined,
        label: l10n.menuPacks,
        route: RoutePaths.promptPacks,
      ),
      _MenuTagData(
        icon: Icons.settings_outlined,
        label: l10n.menuSettings,
        route: RoutePaths.settings,
      ),
      if (isGuest)
        // Optional upgrade, guests only — never a gate on play.
        _MenuTagData(
          icon: Icons.verified_user_outlined,
          label: l10n.menuSignIn,
          route: RoutePaths.signIn,
        )
      else
        _MenuTagData(
          icon: Icons.logout,
          label: l10n.menuSignOut,
          route: _kMenuSignOut,
        ),
    ];

    // A Wrap of icon+label tags, several per row, so the sheet never needs to
    // grow past the screen (the old single-column ListTiles overflowed on
    // short devices). Scrollable as a belt-and-braces guard for large text.
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          AppSpacing.sm,
          AppSpacing.screenHorizontal,
          pageBottomInset(context),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const gap = AppSpacing.sm;
            final width =
                (constraints.maxWidth - gap * (_kMenuColumns - 1)) /
                _kMenuColumns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final tag in tags)
                  SizedBox(width: width, child: _MenuTag(data: tag)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One menu tag: a rounded tile with its glyph on top and its label below.
class _MenuTagData {
  const _MenuTagData({
    required this.icon,
    required this.label,
    required this.route,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final String route;
  final int badge;
}

class _MenuTag extends StatelessWidget {
  const _MenuTag({required this.data});

  final _MenuTagData data;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.surfaceAlt,
      borderRadius: BorderRadius.circular(AppRadius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(data.route),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.lg,
            horizontal: AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    data.icon,
                    size: AppIconSizes.lg,
                    color: context.palette.foreground,
                  ),
                  if (data.badge > 0)
                    Positioned(
                      right: -AppSpacing.sm,
                      top: -AppSpacing.xs,
                      child: IgnorePointer(
                        child: VCountBadge(count: data.badge),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                data.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.palette.foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
