import 'package:flutter/material.dart';
import 'package:samay/core/design_tokens/app_colors.dart';
import 'package:samay/core/design_tokens/app_radius.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/services/minigame_service.dart';
import 'package:samay/core/theme/app_palette_context.dart';
import 'package:samay/features/minigames/logic/minigame_meta.dart';
import 'package:samay/l10n/app_localizations.dart';

/// Opens the "Cómo se juega" panel for [type].
///
/// Every play screen shows the same help affordance in its header so a player
/// who was never briefed can read the loop without leaving the game. The steps
/// come from [MinigameMeta.rules], so a new game only needs its four lines.
Future<void> openMinigameHowTo(BuildContext context, MinigameType type) {
  final l10n = AppLocalizations.of(context);
  final palette = context.palette;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: palette.surface,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.minigamesRulesTitle,
              style: Theme.of(
                sheet,
              ).textTheme.headlineSmall?.copyWith(color: palette.foreground),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              type.tagline(l10n),
              style: Theme.of(
                sheet,
              ).textTheme.bodyMedium?.copyWith(color: palette.mutedForeground),
            ),
            const SizedBox(height: AppSpacing.lg),
            for (final (i, line) in type.rules(l10n).indexed) ...[
              if (i > 0) const SizedBox(height: AppSpacing.md),
              _HowToStep(index: i + 1, line: line),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The header action that opens [openMinigameHowTo].
class MinigameHowToButton extends StatelessWidget {
  const MinigameHowToButton({super.key, required this.type});

  final MinigameType type;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return IconButton(
      icon: const Icon(Icons.help_outline, size: 22),
      color: context.palette.foreground,
      tooltip: l10n.minigamesRulesAction,
      onPressed: () => openMinigameHowTo(context, type),
    );
  }
}

/// One numbered rule line: a filled index chip beside its sentence.
class _HowToStep extends StatelessWidget {
  const _HowToStep({required this.index, required this.line});

  final int index;
  final String line;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: palette.surfaceAlt,
          ),
          child: Text(
            '$index',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: palette.foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            line,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.softGray),
          ),
        ),
      ],
    );
  }
}
