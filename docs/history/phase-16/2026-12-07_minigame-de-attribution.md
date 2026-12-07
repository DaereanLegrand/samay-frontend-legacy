# 2026-12-07 — Minigame subsystem rebuilt; former-contributor code retired

## Why

Two developers who had early write access (`bryansucabs`, `felix-gy`) are gone.
Their code is being removed from the current tree and re-implemented from
scratch so the shipped product carries only owner-authored code. History is not
rewritten (that was an explicit decision); only the working tree changes.

A full authorship audit drove the scope: every file they authored, plus every
contaminated region of a shared file, was either deleted or rewritten. The
truth-or-dare and single-device pass-the-phone screens were owner-authored and
were left untouched.

## What changed

### Deleted (frontend)
- `screens/charades_screen.dart`, `screens/drunk_bottle_screen.dart`,
  `screens/two_lies_screen.dart`
- `widgets/minigame_shared_widgets.dart`, `widgets/minigame_rules_sheet.dart`
- `logic/two_lies_one_truth.dart`
- `docs/history/phase-16/2026-09-08_two-lies-one-truth-minigame.md`

### New (frontend)
- `screens/brujula_screen.dart` — Brújula (was Botella). A compass needle over a
  dial; the server draws the bearing, the client only renders.
- `widgets/compass_dial.dart` — the dial painter + seat labels, authored fresh.
- `screens/charades_screen.dart` — multi-device charades, reimplemented around
  the owner's `kCharadesDecks` and the same tilt/hit/pass feel as the
  single-device screen.
- `screens/two_truths_screen.dart` + `logic/two_truths.dart` — 2 Lies, 1 Truth,
  reimplemented (editor, decrypted voter card, tally).
- `widgets/minigame_how_to_sheet.dart` — the shared "Cómo se juega" sheet and
  its header button (replaces the deleted rules sheet).

### Rewritten (shared, were contaminated)
- `logic/minigame_engine.dart` — game-accessor names renamed to `compass*` /
  `charades*`; `ReactionKind` vote arms renamed; comments re-authored. Wire keys
  (`bottle_*`, `charades_*`, `vote_*`) are unchanged protocol.
- `core/services/minigame_service.dart` — compass/charades RPC wrappers and
  their status mappers rewritten with new structure and copy.
- `providers/minigames_providers.dart` — notifier methods renamed
  (`spinCompass` / `stopCompass`).
- `logic/minigame_meta.dart` — compass icon, `kBrujulaMinPlayers`, rebranded
  copy hooks.
- `screens/minigames_screen.dart`, `screens/minigame_session_detail_screen.dart`,
  `screens/minigame_detail_screen.dart`, `router/app_router.dart`,
  `router/route_paths.dart` — contaminated regions rewritten; routes renamed to
  `brujula` / `twoTruths`.
- Incidental files re-typed: `design_tokens/app_typography.dart`,
  `groups/screens/group_detail_screen.dart`, `shared/widgets/v_pill_tab_bar.dart`,
  `groups/widgets/member_actions_sheet.dart`, `analysis_options.yaml`.

### l10n
- Removed the former contributors' unused keys; rewrote the still-used ones
  (`truthDareRule*`, `bottleRule*`, `twoLiesRule*`, the `minigamesWaitingReady*`
  pair, the two-lies game name/explanation/tagline) in new copy.
- Added `brujula*` keys and the missing two-liars editor strings; regenerated
  `app_localizations*.dart`.

### Backend (migrations rewritten in place — no launch yet)
- `208`–`213`, `219`, `220` re-authored with identical RPC signatures/statuses
  and wire values.
- `test/opt-028-minigame-two-lies.sh` and the two-liars section of
  `supabase/tests/schema_test.sql` rewritten.

## Naming
- Botella → **Brújula** (wire value `drunk_bottle` kept for schema compat;
  display, icon and copy rebranded).
- Charadas and 2 Mentiras 1 Verdad keep their names; their code is 100% new.
- The owner's recent single-device charades rework is the reference the new
  multiplayer screen matches.

## Verification
```bash
dart analyze lib   # No issues found!
flutter test       # 115/115
make check         # clean
```
Backend: RPC signatures diffed against `HEAD` (identical); `bash -n` on the
test script; `rg "bryansucabs|felix-gy"` returns nothing in the rewritten files.

## Notes
- `git blame` still shows the old authors on lines whose text is byte-identical
  to protocol boilerplate (e.g. `case 'ok':`, constructor initializers for the
  `charades_*` fields). Those strings must not change; re-authoring them would
  break the wire contract. Removing that residual attribution requires a history
  rewrite, which was declined.
- The same rewrite is applied to the full-features / old-main branches (see the
  per-branch commits).

## Follow-up — the wire protocol was renamed too

The client/DB contract itself carried contributor-chosen names, so it was
rewritten in the same pass:

- game types: `drunk_bottle` → `compass`, `two_lies_one_truth` → `two_truths`,
  `charades` → `charadas` (the product keeps the "Charadas" name).
- RPCs: `spin_drunk_bottle` → `compass_throw`, `stop_drunk_bottle` →
  `compass_settle`, `set_drunk_bottle_spin` → `set_compass_spin`,
  `start_charades_turn` → `charadas_start`, `charades_answer` →
  `charadas_judge`, `end_charades_turn` → `charadas_end`,
  `set_minigame_public` → `set_open_partida`, `list_public_minigames` →
  `list_open_partidas`.
- game-state keys: `bottle_*` → `compass_*`, `charades_*` → `charadas_*`.
- vote wire values: `vote_0/1/2` → `pick_0/1/2`.
- migrations renamed to match (208 two_truths, 209 compass, 210 compass_dial,
  211 open, 212/213 charadas, 227 compass_sober).

DB and client were verified key-for-key: every `compass_*`/`charadas_*` JSON key
the DB writes is exactly the key the engine parses, and every RPC string the
client calls exists in the migrations.
