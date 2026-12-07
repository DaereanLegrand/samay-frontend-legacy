import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/extensions/error_mapper.dart';
import 'package:samay/core/providers/auth_provider.dart';
import 'package:samay/core/services/minigame_service.dart';
import 'package:samay/core/theme/app_palette_context.dart';
import 'package:samay/features/minigames/logic/minigame_engine.dart';
import 'package:samay/features/minigames/logic/minigame_meta.dart';
import 'package:samay/features/minigames/providers/minigames_providers.dart';
import 'package:samay/features/minigames/widgets/compass_dial.dart';
import 'package:samay/features/minigames/widgets/minigame_how_to_sheet.dart';
import 'package:samay/features/minigames/widgets/minigame_play_header.dart';
import 'package:samay/features/minigames/widgets/minigame_session_surface.dart';
import 'package:samay/l10n/app_localizations.dart';
import 'package:samay/shared/widgets/state_views.dart';
import 'package:samay/shared/widgets/v_button.dart';
import 'package:samay/shared/widgets/v_header_bar.dart';

/// Multi-device Brújula.
///
/// The room is dealt around a compass dial; whoever's turn it is launches the
/// throw. The SERVER draws the resting bearing and derives the seat it points
/// at, so every device renders the same result, and the prompt for the chosen
/// player streams to the table.
class BrujulaScreen extends ConsumerWidget {
  const BrujulaScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(minigameGameStateProvider(sessionId));
    final myId = ref.watch(authStateProvider).valueOrNull?.user?['id'] as String?;
    final roster =
        ref.watch(minigameParticipantsProvider(sessionId)).valueOrNull ??
        const <MinigameParticipant>[];
    final nameLower = minigameGameNameLower(
      l10n,
      MinigameType.drunkBottle.value,
    );

    final title = state.when(
      loading: () => minigameStatusTitle(
        word: l10n.minigamesBarWaiting,
        secondary: nameLower,
        l10n: l10n,
      ),
      error: (_, _) => minigameStatusTitle(
        word: l10n.minigamesBarError,
        secondary: nameLower,
        l10n: l10n,
      ),
      data: (s) {
        final sk = s.skeleton;
        final thrownBy = sk.compassThrownBy;
        if (sk.compassChosenId != null && !sk.compassSpinning) {
          final chosen = roster
                  .where((p) => p.id == sk.compassChosenId)
                  .map((p) => p.username)
                  .firstOrNull ??
              '';
          if (chosen.isNotEmpty) {
            return minigameStatusTitle(
              word: l10n.brujulaLandedOn(chosen),
              secondary: nameLower,
              l10n: l10n,
            );
          }
        }
        if (thrownBy != null && sk.compassSpinning) {
          return minigameStatusTitle(
            word: l10n.brujulaSpinning,
            secondary: nameLower,
            l10n: l10n,
          );
        }
        return null;
      },
    );

    final inks = MinigameInks.of(context);
    return MinigameSessionSurface(
      sessionId: sessionId,
      child: Scaffold(
        backgroundColor: inks.themed ? inks.surface : context.palette.background,
        body: VHeaderBar(
          titleWidget: title,
          title: title == null ? nameLower : null,
          actions: const [MinigameHowToButton(type: MinigameType.drunkBottle)],
          child: state.when(
            loading: () => const VLoadingView(),
            error: (e, _) => Center(child: Text(e.toAppError().message)),
            data: (s) => _BrujulaBody(
              sessionId: sessionId,
              state: s,
              myId: myId,
              roster: roster,
            ),
          ),
        ),
      ),
    );
  }
}

class _BrujulaBody extends ConsumerStatefulWidget {
  const _BrujulaBody({
    required this.sessionId,
    required this.state,
    required this.myId,
    required this.roster,
  });

  final String sessionId;
  final MinigameGameState state;
  final String? myId;
  final List<MinigameParticipant> roster;

  @override
  ConsumerState<_BrujulaBody> createState() => _BrujulaBodyState();
}

class _BrujulaBodyState extends ConsumerState<_BrujulaBody> {
  bool _busy = false;

  MinigameGameStateNotifier get _notifier =>
      ref.read(minigameGameStateProvider(widget.sessionId).notifier);

  Future<void> _run(Future<void> Function() op) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await op();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toAppError().message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sk = widget.state.skeleton;
    final seats = [
      for (final p in widget.roster) CompassSeat(id: p.id, name: p.username),
    ];
    final spinning = sk.compassSpinning;
    final chosen = sk.compassChosenId;
    final angle = sk.compassAngle ?? 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.lg,
        AppSpacing.screenHorizontal,
        AppSpacing.xl,
      ),
      child: Column(
        children: [
          const Spacer(),
          if (seats.length < 3)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: Text(
                l10n.brujulaMinPlayers,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.palette.mutedForeground,
                ),
              ),
            )
          else
            CompassDial(
              seats: seats,
              angle: angle,
              highlightId: spinning ? null : chosen,
              size: 300,
            ),
          const Spacer(),
          if (chosen != null && !spinning && sk.compassDare != null)
            _DareCard(
              prompt: sk.compassDare!,
              tier: sk.compassDareTier,
              name: widget.roster
                      .where((p) => p.id == chosen)
                      .map((p) => p.username)
                      .firstOrNull ??
                  '',
            )
          else if (!spinning)
            VButton.emphasized(
              label: l10n.brujulaSpin,
              loading: _busy,
              onPressed: seats.length < 3
                  ? null
                  : () => _run(_notifier.spinCompass),
            )
          else
            VButton.emphasized(
              label: l10n.brujulaStop,
              loading: _busy,
              onPressed: () => _run(_notifier.stopCompass),
            ),
        ],
      ),
    );
  }
}

class _DareCard extends StatelessWidget {
  const _DareCard({required this.prompt, required this.tier, required this.name});

  final String prompt;
  final String? tier;
  final String name;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        border: Border.all(color: palette.hairline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (tier != null) CompassTierChip(label: tier!),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            prompt,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}
