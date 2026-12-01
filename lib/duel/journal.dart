import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../src/rust/api/duel.dart';

class DuelJournal {
  DuelJournal(this.store);
  static const key = 'riftborn.duel.v1';
  final SharedPreferencesAsync store;
  Future<void> _pending = Future.value();
  final saveFailed = ValueNotifier(false);

  Future<DuelSession?> restore() async {
    await _pending;
    final raw = await store.getString(key);
    if (raw == null) return null;
    if (raw.length > 16384) throw const FormatException('Invalid duel size');
    final root = jsonDecode(raw);
    if (root is! List ||
        root.length != 5 ||
        root[0] is! bool ||
        root[1] is! int ||
        root[2] is! int ||
        root[3] is! int ||
        root[4] is! List ||
        root[1] < 0 ||
        root[1] > 2 ||
        root[2] < 0 ||
        root[2] > 2 ||
        root[3] < 0 ||
        root[3] > 0x7fffffff) {
      throw const FormatException('Invalid duel journal');
    }
    final session = DuelSession._(this, root[0], root[1], root[2], root[3]);
    try {
      for (final action in root[4]) {
        if (action is! List ||
            !action.every((item) => item is int && item >= -1 && item <= 9) ||
            !session._apply(action.cast<int>())) {
          throw const FormatException('Invalid duel action');
        }
        session._actions.add(action.cast<int>());
      }
      return session;
    } catch (_) {
      session.dispose();
      rethrow;
    }
  }

  DuelSession create(bool solo, int first, int second) {
    final session = DuelSession._(
      this,
      solo,
      first,
      second,
      Random.secure().nextInt(1 << 31),
    );
    save(session);
    return session;
  }

  void save(DuelSession session) {
    final raw = jsonEncode([
      session.solo,
      session.first,
      session.second,
      session.seed,
      session._actions,
    ]);
    _pending = _pending.then((_) async {
      try {
        await store.setString(key, raw);
        saveFailed.value = false;
      } catch (error) {
        debugPrint('Duel save failed: $error');
        saveFailed.value = true;
      }
    });
    unawaited(_pending);
  }
}

class DuelSession {
  DuelSession._(this.journal, this.solo, this.first, this.second, this.seed)
    : engine = startDuel(solo: solo, first: first, second: second, seed: seed);

  final DuelJournal journal;
  final bool solo;
  final int first, second, seed;
  final Duel engine;
  final _actions = <List<int>>[];

  bool _apply(List<int> action) => switch (action.length) {
    1 when action[0] == 1 => engine.advance(),
    3 when action[0] == 2 => engine.restOrReplace(
      reward: action[1],
      replaced: action[2],
    ),
    7 when action[0] == 0 && action[1] >= 0 && action[1] < 2 => engine.submit(
      seat: action[1],
      plan: action.sublist(2),
    ),
    _ => false,
  };

  bool record(List<int> action) {
    if (!_apply(action)) return false;
    _actions.add(action);
    journal.save(this);
    return true;
  }

  void dispose() => engine.dispose();
}
