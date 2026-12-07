import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/extensions/error_mapper.dart';
import 'package:samay/core/providers/auth_provider.dart';
import 'package:samay/core/services/minigame_service.dart';
import 'package:samay/core/theme/app_palette_context.dart';
import 'package:samay/features/minigames/logic/minigame_engine.dart';
import 'package:samay/features/minigames/logic/minigame_meta.dart';
import 'package:samay/features/minigames/logic/two_truths.dart';
import 'package:samay/features/minigames/providers/minigames_providers.dart';
import 'package:samay/features/minigames/widgets/minigame_how_to_sheet.dart';
import 'package:samay/features/minigames/widgets/minigame_play_header.dart';
import 'package:samay/features/minigames/widgets/minigame_session_surface.dart';
import 'package:samay/l10n/app_localizations.dart';
import 'package:samay/shared/widgets/state_views.dart';
import 'package:samay/shared/widgets/v_button.dart';
import 'package:samay/shared/widgets/v_header_bar.dart';

/// Multi-device "2 mentiras, 1 verdad".
///
/// The subject writes three statements (one true) and submits them encrypted;
/// the other players decrypt and vote for the one they believe. When every
/// non-subject has voted or passed, the round advances on its own.
class TwoTruthsScreen extends ConsumerWidget {
  const TwoTruthsScreen({super.key, required this.sessionId});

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
      MinigameType.twoLiesOneTruth.value,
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
        if (sk.subjectId == null) return null;
        final subject = roster
                .where((p) => p.id == sk.subjectId)
                .map((p) => p.username)
                .firstOrNull ??
            '';
        if (sk.isFinished) {
          return minigameStatusTitle(
            word: l10n.minigamesBarLeaderboard,
            secondary: nameLower,
            l10n: l10n,
          );
        }
        return minigameTurnTitle(
          isMine: sk.subjectId == myId,
          displayName: subject,
          secondary: nameLower,
          l10n: l10n,
        );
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
          actions: const [
            MinigameHowToButton(type: MinigameType.twoLiesOneTruth),
          ],
          child: state.when(
            loading: () => const VLoadingView(),
            error: (e, _) => Center(child: Text(e.toAppError().message)),
            data: (s) => _TwoTruthsBody(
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

class _TwoTruthsBody extends ConsumerWidget {
  const _TwoTruthsBody({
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
  Widget build(BuildContext context, WidgetRef ref) {
    final sk = state.skeleton;
    final isSubject = sk.subjectId == myId;
    final answered = sk.answer != null;

    if (isSubject && !answered) {
      return _StatementEditor(sessionId: sessionId, round: sk.round);
    }
    if (!answered) {
      return const Center(child: VLoadingView());
    }
    if (isSubject) {
      return _SubjectTally(
        sessionId: sessionId,
        state: state,
        voters: (roster.length - 1).clamp(0, 9999),
      );
    }
    return _VoterView(sessionId: sessionId, state: state, myId: myId);
  }
}

/// The subject writes three statements and marks the true one.
class _StatementEditor extends ConsumerStatefulWidget {
  const _StatementEditor({required this.sessionId, required this.round});

  final String sessionId;
  final int round;

  @override
  ConsumerState<_StatementEditor> createState() => _StatementEditorState();
}

class _StatementEditorState extends ConsumerState<_StatementEditor> {
  final _controllers = List.generate(
    kTwoTruthsStatementCount,
    (_) => TextEditingController(),
  );
  int _truthSlot = 0;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final statements = [
      for (var i = 0; i < kTwoTruthsStatementCount; i++)
        TwoTruthsStatement(
          slot: i,
          body: _controllers[i].text.trim(),
          isTrue: i == _truthSlot,
        ),
    ];
    final payload = TwoTruthsPayload(
      statements: statements,
      truthSlot: _truthSlot,
    );
    if (!payload.isComplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.minigamesTwoLiesFillAllError)),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final cipher = ref.read(minigameCipherProvider(widget.sessionId));
      final encrypted = await cipher.encryptAnswerText(
        payload.encode(),
        widget.round,
      );
      await ref
          .read(minigameGameStateProvider(widget.sessionId).notifier)
          .submitAnswer(answerCiphertext: encrypted);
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.lg,
        AppSpacing.screenHorizontal,
        AppSpacing.xl,
      ),
      children: [
        Text(
          l10n.minigamesTwoLiesInstructions,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: context.palette.mutedForeground,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        for (var i = 0; i < kTwoTruthsStatementCount; i++) ...[
          Row(
            children: [
              Checkbox(
                value: _truthSlot == i,
                onChanged: (_) => setState(() => _truthSlot = i),
              ),
              Text(
                l10n.minigamesTwoLiesTruthBadge,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
          TextField(
            controller: _controllers[i],
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(
              hintText: l10n.minigamesTwoLiesStatementPlaceholder(i + 1),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        const SizedBox(height: AppSpacing.md),
        VButton.emphasized(
          label: l10n.minigamesTwoLiesSubmitStatements,
          loading: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
    );
  }
}

/// The subject sees their statements (decrypted locally) and the live tally.
class _SubjectTally extends StatelessWidget {
  const _SubjectTally({
    required this.sessionId,
    required this.state,
    required this.voters,
  });

  final String sessionId;
  final MinigameGameState state;

  /// How many other players can vote this round (roster minus the subject).
  final int voters;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sk = state.skeleton;
    final subjectId = sk.subjectId ?? '';
    final votes = sk.reactionCounts[subjectId] ?? 0;
    final passes = sk.reactionPassCounts[subjectId] ?? 0;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.minigamesTwoLiesWaitingVotes(votes + passes, voters),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              '${votes + passes}',
              style: Theme.of(context).textTheme.displayLarge,
            ),
          ],
        ),
      ),
    );
  }
}

/// A voter decrypts the subject's statements and picks the truth.
class _VoterView extends ConsumerStatefulWidget {
  const _VoterView({
    required this.sessionId,
    required this.state,
    required this.myId,
  });

  final String sessionId;
  final MinigameGameState state;
  final String? myId;

  @override
  ConsumerState<_VoterView> createState() => _VoterViewState();
}

class _VoterViewState extends ConsumerState<_VoterView> {
  TwoTruthsPayload? _payload;
  bool _decrypting = true;
  int? _picked;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _decrypt();
  }

  @override
  void didUpdateWidget(covariant _VoterView old) {
    super.didUpdateWidget(old);
    if (old.state.skeleton.answer?.answerCiphertext !=
        widget.state.skeleton.answer?.answerCiphertext) {
      _decrypt();
    }
  }

  Future<void> _decrypt() async {
    final ciphertext = widget.state.skeleton.answer?.answerCiphertext;
    if (ciphertext == null || ciphertext.isEmpty) {
      setState(() => _decrypting = false);
      return;
    }
    try {
      final cipher = ref.read(minigameCipherProvider(widget.sessionId));
      final raw = await cipher.decryptAnswerText(
        ciphertext,
        widget.state.skeleton.round,
      );
      if (!mounted) return;
      setState(() {
        _payload = TwoTruthsPayload.tryDecode(raw);
        _decrypting = false;
      });
    } catch (_) {
      if (mounted) setState(() => _decrypting = false);
    }
  }

  Future<void> _vote(int slot) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _picked = slot;
    });
    try {
      await ref
          .read(minigameGameStateProvider(widget.sessionId).notifier)
          .react(twoTruthsReactionForSlot(slot));
    } catch (e) {
      if (mounted) {
        setState(() => _picked = null);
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
    if (_decrypting) return const Center(child: VLoadingView());
    final payload = _payload;
    if (payload == null) {
      return Center(
        child: Text(l10n.minigamesTwoLiesWaitingSubject('')),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.lg,
        AppSpacing.screenHorizontal,
        AppSpacing.xl,
      ),
      children: [
        Text(
          l10n.minigamesTwoLiesGuessPrompt,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.lg),
        for (final s in payload.statements)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(AppSpacing.lg),
                side: BorderSide(
                  color: _picked == s.slot
                      ? context.palette.foreground
                      : context.palette.hairline,
                ),
              ),
              onPressed: _busy ? null : () => _vote(s.slot),
              child: Text(s.body),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        VButton.outlined(
          label: l10n.minigamesLocalSkip,
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await ref
                        .read(
                          minigameGameStateProvider(widget.sessionId).notifier,
                        )
                        .pasar();
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
      ],
    );
  }
}
