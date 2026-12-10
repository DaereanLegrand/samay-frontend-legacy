import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:samay/core/providers/service_providers.dart';
import 'package:samay/features/minigames/logic/minigame_type.dart';
import 'package:samay/core/services/prompt_pack_service.dart';
import 'package:samay/features/minigames/local/local_prompt_pack.dart';
import 'package:samay/features/packs/packs_repository.dart';

/// Prompt-pack RPC service, bound to the app's Supabase client.
final promptPackServiceProvider = Provider<PromptPackService>((ref) {
  return PromptPackService(client: ref.watch(supabaseClientProvider));
});

/// Cache-first pack repository (catalogue + pack contents + offline engine
/// banks). One instance per container so concurrent screens share the cache.
final packsRepositoryProvider = Provider<PacksRepository>((ref) {
  return PacksRepository(
    service: ref.watch(promptPackServiceProvider),
    cache: ref.watch(hiveServiceProvider),
  );
});

/// The pack catalogue (`list_prompt_packs`).
///
/// The catalogue is small and is the one surface where a stale cache is most
/// visible (a removed/renamed pack lingered forever), so this read refreshes
/// from the server and writes the result back to the cache. Offline it still
/// falls back to the cached copy — the single-device engine reads its banks
/// from [localPacksForProvider], never from this catalogue.
final promptPacksProvider = FutureProvider<List<PromptPackInfo>>((ref) {
  return ref.watch(packsRepositoryProvider).refresh();
});

/// One pack's content (`get_prompt_pack`) for the read-only preview:
/// network-first (so server-side content edits show up), cached fallback
/// offline.
///
/// Throws `ConflictError(code: 'pack_locked')` for a locked pack — the screen
/// routes that into the paywall instead of an error view.
final promptPackProvider = FutureProvider.family<PromptPackContent, String>((
  ref,
  packId,
) {
  return ref.watch(packsRepositoryProvider).refreshPack(packId);
});

/// Engine-ready prompt banks for [type], read from the on-device cache only
/// (fully offline — the single-device match source).
final localPacksForProvider =
    FutureProvider.family<List<LocalPromptPack>, MinigameType>((ref, type) {
      return ref.watch(packsRepositoryProvider).localPacksFor(type);
    });

/// The pack a single-device match will play from: cached when possible, one
/// network fetch on a cold cache.
final localMatchPackProvider =
    FutureProvider.family<LocalPromptPack, MinigameType>((ref, type) {
      return ref.watch(packsRepositoryProvider).ensurePackFor(type);
    });
