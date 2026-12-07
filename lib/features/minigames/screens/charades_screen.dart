import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:samay/core/design_tokens/app_colors.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/extensions/error_mapper.dart';
import 'package:samay/core/providers/auth_provider.dart';
import 'package:samay/core/services/minigame_service.dart';
import 'package:samay/core/theme/app_palette_context.dart';
import 'package:samay/features/minigames/local/charades_decks.dart';
import 'package:samay/features/minigames/logic/minigame_engine.dart';
import 'package:samay/features/minigames/logic/minigame_meta.dart';
import 'package:samay/features/minigames/providers/minigames_providers.dart';
import 'package:samay/features/minigames/widgets/minigame_how_to_sheet.dart';
import 'package:samay/features/minigames/widgets/minigame_play_header.dart';
import 'package:samay/features/minigames/widgets/minigame_session_surface.dart';
import 'package:samay/l10n/app_localizations.dart';
import 'package:samay/shared/widgets/state_views.dart';
import 'package:samay/shared/widgets/v_button.dart';
import 'package:samay/shared/widgets/v_header_bar.dart';

/// Multi-device Charadas.
///
/// One player takes the phone (forehead up) while the room acts the word out.
/// The turn is anchored to a SERVER deadline shared by every device, and the
/// current word / hit / miss counters stream live through the game-state
/// channel, so the whole table sees the same clock and the same word.
///
/// The deck catalogue is the owner's [kCharadesDecks] (Peruvian categories), so
/// single-device and multi-device draw from the same words.
class CharadesScreen extends ConsumerWidget {
  const CharadesScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(minigameGameStateProvider(sessionId));
    final myId = ref.watch(authStateProvider).valueOrNull?.user?['id'] as String?;
    final roster =
        ref.watch(minigameParticipantsProvider(sessionId)).valueOrNull ??
        const <MinigameParticipant>[];
    final nameLower = minigameGameNameLower(l10n, MinigameType.charades.value);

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
        if (sk.charadesIsPlaying) {
          final name = roster
                  .where((p) => p.id == sk.charadesHolderId)
                  .map((p) => p.username)
                  .firstOrNull ??
              '';
          return minigameTurnTitle(
            isMine: sk.charadesIsMyTurn(myId),
            displayName: name,
            secondary: nameLower,
            l10n: l10n,
          );
        }
        if (sk.charadesStage == 'summary') {
          return minigameStatusTitle(
            word: l10n.charadesTimeUp,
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
          actions: const [MinigameHowToButton(type: MinigameType.charades)],
          child: state.when(
            loading: () => const VLoadingView(),
            error: (e, _) => Center(child: Text(e.toAppError().message)),
            data: (s) => _CharadesBody(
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

class _CharadesBody extends ConsumerStatefulWidget {
  const _CharadesBody({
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
  ConsumerState<_CharadesBody> createState() => _CharadesBodyState();
}

class _CharadesBodyState extends ConsumerState<_CharadesBody> {
  Timer? _ticker;
  bool _busy = false;
  bool _closing = false;

  /// The deck the starter picked (null = all decks).
  String? _deck;
  int _seconds = 60;

  MinigameGameStateNotifier get _notifier =>
      ref.read(minigameGameStateProvider(widget.sessionId).notifier);

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _maybeCloseOnTimeout(),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Closes a turn whose server deadline passed even if the holder walked away,
  /// so the table never freezes on an expired clock. Only one client needs to
  /// win this race; the RPC tolerates a late second call.
  Future<void> _maybeCloseOnTimeout() async {
    final sk = widget.state.skeleton;
    if (!sk.charadesIsPlaying || _closing) return;
    final deadline = sk.charadesDeadline;
    if (deadline == null) return;
    if (DateTime.now().isBefore(deadline)) return;
    _closing = true;
    try {
      await _notifier.endCharadesTurn();
    } catch (_) {
      // Someone else closed it first; the stream already carries the summary.
    } finally {
      _closing = false;
    }
  }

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
    final sk = widget.state.skeleton;
    if (sk.charadesIsPlaying) {
      return _RunningTurn(
        state: widget.state,
        isMine: sk.charadesIsMyTurn(widget.myId),
        busy: _busy,
        onHit: () => _run(() => _notifier.charadesAnswer(correct: true)),
        onMiss: () => _run(() => _notifier.charadesAnswer(correct: false)),
        onStop: () => _run(_notifier.endCharadesTurn),
      );
    }
    if (sk.charadesStage == 'summary') {
      return _TurnSummary(
        state: widget.state,
        roster: widget.roster,
        onNext: () => _startTurn(sk.charadesDeck),
      );
    }
    return _Starter(
      decks: kCharadesDecks,
      selectedDeck: _deck,
      seconds: _seconds,
      busy: _busy,
      onDeck: (id) => setState(() => _deck = id),
      onSeconds: (s) => setState(() => _seconds = s),
      onStart: () => _startTurn(_deck),
    );
  }

  Future<void> _startTurn(String? deck) => _run(
    () => _notifier.startCharadesTurn(category: deck, seconds: _seconds),
  );
}

/// The idle screen: pick a deck and a turn length, then take the phone.
class _Starter extends StatelessWidget {
  const _Starter({
    required this.decks,
    required this.selectedDeck,
    required this.seconds,
    required this.busy,
    required this.onDeck,
    required this.onSeconds,
    required this.onStart,
  });

  final List<CharadesDeck> decks;
  final String? selectedDeck;
  final int seconds;
  final bool busy;
  final ValueChanged<String?> onDeck;
  final ValueChanged<int> onSeconds;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.lg,
        AppSpacing.screenHorizontal,
        AppSpacing.xl,
      ),
      children: [
        Text(
          l10n.charadesHoldForehead,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: AppColors.softGray),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          l10n.charadesPickCategory,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _DeckChip(
              label: l10n.charadesCategoryAll,
              emoji: '🌐',
              selected: selectedDeck == null,
              onTap: () => onDeck(null),
            ),
            for (final deck in decks)
              _DeckChip(
                label: _deckLabel(l10n, deck),
                emoji: deck.emoji,
                selected: selectedDeck == deck.id,
                onTap: () => onDeck(deck.id),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          l10n.charadesDuration,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            for (final s in const [30, 60, 90]) ...[
              Expanded(
                child: _SecondsChip(
                  seconds: s,
                  selected: seconds == s,
                  onTap: () => onSeconds(s),
                ),
              ),
              if (s != 90) const SizedBox(width: AppSpacing.sm),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        VButton.emphasized(
          label: l10n.charadesStartTurn,
          loading: busy,
          onPressed: busy ? null : onStart,
        ),
      ],
    );
  }

  static String _deckLabel(AppLocalizations l10n, CharadesDeck deck) {
    return switch (deck.labelKey) {
      'Animals' => l10n.charadesCategoryAnimals,
      'Pop' => l10n.charadesCategoryPop,
      'Literature' => l10n.charadesCategoryLiterature,
      'Art' => l10n.charadesCategoryArt,
      'Sports' => l10n.charadesCategorySports,
      'Drama' => l10n.charadesCategoryDrama,
      'Food' => l10n.charadesCategoryFood,
      _ => deck.id,
    };
  }
}

class _DeckChip extends StatelessWidget {
  const _DeckChip({
    required this.label,
    required this.emoji,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: selected ? palette.foreground : palette.surfaceAlt,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? Colors.transparent : palette.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Text(
            '$emoji  $label',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: selected ? palette.background : palette.foreground,
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondsChip extends StatelessWidget {
  const _SecondsChip({
    required this.seconds,
    required this.selected,
    required this.onTap,
  });

  final int seconds;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: selected ? palette.foreground : palette.surfaceAlt,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? Colors.transparent : palette.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Center(
            child: Text(
              '${seconds}s',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: selected ? palette.background : palette.foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The running turn: the current word huge in the middle, a shared clock, and
/// hit / miss / stop controls for whoever is holding the phone.
class _RunningTurn extends ConsumerStatefulWidget {
  const _RunningTurn({
    required this.state,
    required this.isMine,
    required this.busy,
    required this.onHit,
    required this.onMiss,
    required this.onStop,
  });

  final MinigameGameState state;
  final bool isMine;
  final bool busy;
  final VoidCallback onHit;
  final VoidCallback onMiss;
  final VoidCallback onStop;

  @override
  ConsumerState<_RunningTurn> createState() => _RunningTurnState();
}

class _RunningTurnState extends ConsumerState<_RunningTurn> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sk = widget.state.skeleton;
    final remaining = sk.charadesDeadline == null
        ? sk.charadesSeconds
        : sk.charadesDeadline!.difference(DateTime.now()).inSeconds.clamp(0, 9999);

    if (!widget.isMine) {
      // Spectators watch the word and clock so the room can act it out.
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              l10n.charadesActNow,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              '$remaining',
              style: Theme.of(context).textTheme.displayLarge,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.lg,
        AppSpacing.screenHorizontal,
        AppSpacing.xl,
      ),
      child: Column(
        children: [
          Text('$remaining', style: Theme.of(context).textTheme.displayMedium),
          const Spacer(),
          Text(
            sk.charadesWord ?? '',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displayLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '${sk.charadesHits} ✓   ${sk.charadesMisses} ✗',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: AppColors.softGray),
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: VButton.outlined(
                  label: l10n.charadesPass,
                  onPressed: widget.busy ? null : _haptic(widget.onMiss),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: VButton.emphasized(
                  label: l10n.charadesHit,
                  onPressed: widget.busy ? null : _haptic(widget.onHit),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton(
            onPressed: widget.busy ? null : widget.onStop,
            child: Text(l10n.charadesFinish),
          ),
        ],
      ),
    );
  }

  VoidCallback _haptic(VoidCallback action) => () {
    HapticFeedback.selectionClick();
    action();
  };
}

/// The turn closed: its word-by-word record and the running scoreboard.
class _TurnSummary extends StatelessWidget {
  const _TurnSummary({
    required this.state,
    required this.roster,
    required this.onNext,
  });

  final MinigameGameState state;
  final List<MinigameParticipant> roster;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sk = state.skeleton;
    final byId = {for (final p in roster) p.id: p.username};
    final scores = sk.charadesScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.lg,
        AppSpacing.screenHorizontal,
        AppSpacing.xl,
      ),
      children: [
        Text(l10n.charadesTimeUp, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.lg),
        for (final e in sk.charadesLog)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  e.correct ? Icons.check : Icons.close,
                  size: 18,
                  color: e.correct ? AppColors.discoGold : AppColors.softGray,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(e.word)),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          l10n.charadesScoreboard,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final e in scores)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(byId[e.key] ?? e.key),
                Text('${e.value}'),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.xxl),
        VButton.emphasized(label: l10n.charadesNextPlayer, onPressed: onNext),
      ],
    );
  }
}
