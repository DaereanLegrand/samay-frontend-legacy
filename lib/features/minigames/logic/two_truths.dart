import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:samay/features/minigames/logic/minigame_engine.dart';

/// Statement slots every "2 mentiras, 1 verdad" round offers. Three is the
/// party-game default: two lies plus one truth.
const int kTwoTruthsStatementCount = 3;

/// One statement in a "2 mentiras, 1 verdad" round.
///
/// [slot] is the position the statement occupies on the card (0-based) and the
/// value the voter's pick refers to; [isTrue] is kept ONLY inside the encrypted
/// payload, never on the wire the server can read.
@immutable
class TwoTruthsStatement {
  const TwoTruthsStatement({
    required this.slot,
    required this.body,
    required this.isTrue,
  });

  final int slot;
  final String body;
  final bool isTrue;

  Map<String, dynamic> toJson() => {
    'index': slot,
    'text': body,
    'is_truth': isTrue,
  };

  factory TwoTruthsStatement.fromJson(Map<String, dynamic> json) {
    final rawSlot = json['index'];
    return TwoTruthsStatement(
      slot: rawSlot is num ? rawSlot.toInt() : 0,
      body: json['text'] is String ? json['text'] as String : '',
      isTrue: json['is_truth'] == true,
    );
  }
}

/// The encrypted round payload for "2 mentiras, 1 verdad".
///
/// The subject writes exactly [kTwoTruthsStatementCount] statements, of which
/// [truthSlot] is the single true one. The whole object is encrypted with the
/// round key before it leaves the device, so the server and other players only
/// ever see ciphertext until they decrypt it themselves.
@immutable
class TwoTruthsPayload {
  const TwoTruthsPayload({
    required this.statements,
    required this.truthSlot,
  });

  final List<TwoTruthsStatement> statements;
  final int truthSlot;

  /// The statement that is actually true, or null when the slots are
  /// inconsistent (defensive: a malformed payload renders nothing rather than
  /// the wrong statement).
  TwoTruthsStatement? get truthStatement {
    for (final s in statements) {
      if (s.slot == truthSlot) return s;
    }
    return null;
  }

  /// Validation used by the editor before it encrypts: every slot filled and a
  /// truth chosen.
  bool get isComplete =>
      statements.length == kTwoTruthsStatementCount &&
      statements.every((s) => s.body.trim().isNotEmpty) &&
      truthSlot >= 0 &&
      truthSlot < kTwoTruthsStatementCount;

  Map<String, dynamic> toJson() => {
    'statements': [for (final s in statements) s.toJson()],
    'truth_index': truthSlot,
  };

  factory TwoTruthsPayload.fromJson(Map<String, dynamic> json) {
    final raw = json['statements'];
    final items = <TwoTruthsStatement>[];
    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          items.add(
            TwoTruthsStatement.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }
    final rawTruth = json['truth_index'];
    return TwoTruthsPayload(
      statements: items,
      truthSlot: rawTruth is num ? rawTruth.toInt() : 0,
    );
  }

  String encode() => jsonEncode(toJson());

  static TwoTruthsPayload? tryDecode(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        return TwoTruthsPayload.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // A corrupt payload is treated as "nothing to show" rather than an error.
    }
    return null;
  }
}

/// The vote slot (0..2) a [ReactionKind] maps to, or null when the kind is not
/// a statement pick.
int? twoTruthsSlotForReaction(ReactionKind? kind) => switch (kind) {
  ReactionKind.voteOne => 0,
  ReactionKind.voteTwo => 1,
  ReactionKind.voteThree => 2,
  _ => null,
};

/// The [ReactionKind] a voter sends to pick [slot].
ReactionKind twoTruthsReactionForSlot(int slot) => switch (slot) {
  0 => ReactionKind.voteOne,
  1 => ReactionKind.voteTwo,
  _ => ReactionKind.voteThree,
};
