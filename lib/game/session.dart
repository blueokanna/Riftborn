import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../src/rust/api/game.dart' as rules;

class Session extends ChangeNotifier {
  Session._(this.seed, this._store) : _match = rules.startMatch(seed: seed);

  static const _key = 'riftborn.match.v1';
  final SharedPreferencesAsync _store;
  int seed;
  rules.Match _match;
  final catalog = rules.templates();
  late rules.Table table = _match.table();
  final _moves = <rules.Move>[];
  Future<void> _write = Future.value();
  bool _disposed = false;
  String? storageNotice;
  rules.Move? draft;
  rules.Forecast? forecast;
  rules.Forecast? lastTurn;
  rules.Move? lastMove;

  int get player => table.turn % 2;
  bool get finished => table.turn >= table.limit;
  int get readyPoints => table.regions
      .where((l) => !l.shell && l.owner == player && table.turn >= l.born + 2)
      .fold(0, (sum, l) => sum + l.points);
  static int _seed() => Random.secure().nextInt(1 << 31);

  static Future<Session> open({SharedPreferencesAsync? store}) async {
    final session = Session._(_seed(), store ?? SharedPreferencesAsync());
    try {
      final saved = await session._store.getString(_key);
      if (saved != null) session._restore(saved);
    } catch (error) {
      session.storageNotice = '上局存档无法读取，已开启新局。';
      debugPrint('Match restore failed: $error');
    }
    if (session.table.turn == 0) session.selectHand(0);
    return session;
  }

  void _restore(String raw) {
    if (raw.length > 4096) throw const FormatException('oversized journal');
    final data = jsonDecode(raw);
    if (data is! List ||
        data.length != 2 ||
        data.first is! int ||
        data.first < 0 ||
        data.first > 0xffffffff ||
        data.last is! List ||
        (data.last as List).length > table.limit) {
      throw const FormatException('invalid match journal');
    }
    final restored = rules.startMatch(seed: data.first);
    final moves = <rules.Move>[];
    try {
      for (final row in data.last) {
        if (row is! List ||
            row.length != 5 ||
            !row.every((v) => v is int) ||
            row[0] < 0 ||
            row[0] >= rules.Verb.values.length ||
            row[1] < 0 ||
            row[1] > 255 ||
            row[2] < 0 ||
            row[2] > table.side ||
            row[3] < 0 ||
            row[3] > table.side ||
            row[4] < 0 ||
            row[4] > 3) {
          throw const FormatException('invalid move');
        }
        final move = rules.Move(
          turn: moves.length,
          verb: rules.Verb.values[row[0]],
          card: row[1],
          x: row[2],
          y: row[3],
          rotation: row[4],
        );
        if (restored.commit(action: move).rule != rules.Rule.legal) {
          throw const FormatException('illegal move');
        }
        moves.add(move);
      }
    } catch (_) {
      restored.dispose();
      rethrow;
    }
    _match.dispose();
    _match = restored;
    seed = data.first;
    _moves.addAll(moves);
    table = _match.table();
  }

  void _save() {
    final raw = jsonEncode([
      seed,
      _moves.map((m) => [m.verb.index, m.card, m.x, m.y, m.rotation]).toList(),
    ]);
    _write = _write.then((_) async {
      try {
        await _store.setString(_key, raw);
      } catch (error) {
        debugPrint('Match save failed: $error');
        if (!_disposed) {
          storageNotice = '存档写入失败，本局仍可继续。';
          notifyListeners();
        }
      }
    });
  }

  void _preview(rules.Move move) {
    if (finished || move == draft) return;
    draft = move;
    forecast = _match.preview(action: move);
    notifyListeners();
  }

  void selectHand(int slot) {
    if (finished || slot < 0 || slot >= table.hand.length) return;
    _preview(
      _match.suggest(slot: slot) ??
          rules.Move(
            turn: table.turn,
            verb: rules.Verb.place,
            card: slot,
            x: 4,
            y: 4,
            rotation: 0,
          ),
    );
  }

  void selectPiece(rules.Piece p) => _preview(
    rules.Move(
      turn: table.turn,
      verb: rules.Verb.shift,
      card: p.id,
      x: p.x,
      y: p.y,
      rotation: p.rotation,
    ),
  );
  void gather() => _preview(
    rules.Move(
      turn: table.turn,
      verb: rules.Verb.gather,
      card: 0,
      x: 0,
      y: 0,
      rotation: 0,
    ),
  );

  void position({int? x, int? y, int? rotation}) {
    final m = draft;
    if (m == null || m.verb == rules.Verb.gather) return;
    _preview(
      rules.Move(
        turn: m.turn,
        verb: m.verb,
        card: m.card,
        x: (x ?? m.x).clamp(-4, table.side + 4),
        y: (y ?? m.y).clamp(-4, table.side + 4),
        rotation: (rotation ?? m.rotation) % 4,
      ),
    );
  }

  void cancel() {
    if (draft == null) return;
    draft = null;
    forecast = null;
    notifyListeners();
  }

  void confirm() {
    final m = draft;
    if (m == null || forecast?.rule != rules.Rule.legal) return;
    final delta = _match.commit(action: m);
    if (delta.rule != rules.Rule.legal) {
      forecast = delta;
      notifyListeners();
      return;
    }
    lastMove = m;
    lastTurn = delta;
    _moves.add(m);
    table = _match.table();
    draft = null;
    forecast = null;
    _save();
    notifyListeners();
  }

  void restart() {
    seed = _seed();
    _match.dispose();
    _match = rules.startMatch(seed: seed);
    table = _match.table();
    _moves.clear();
    draft = null;
    forecast = null;
    lastTurn = null;
    lastMove = null;
    storageNotice = null;
    _save();
    selectHand(0);
  }

  @override
  void dispose() {
    _disposed = true;
    _match.dispose();
    super.dispose();
  }
}
