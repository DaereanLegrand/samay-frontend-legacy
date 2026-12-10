import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:samay/core/router/route_paths.dart';
import 'package:samay/l10n/app_localizations.dart';

/// Shows the guest upsell dialog and, when accepted, opens the account-upgrade
/// screen (Apple/Google linking — the same uid, so friends and progress are
/// kept). Returns `true` when the upgrade screen was opened.
///
/// Used as the gate for account-only actions (rename, buying) and as the
/// profile's optional prompt.
Future<bool> promptGuestUpgrade(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.guestUpsellTitle),
      content: Text(l10n.guestUpsellBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l10n.guestUpsellLater),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l10n.guestUpsellCta),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return false;
  context.push(RoutePaths.signIn);
  return true;
}
