import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../src/rust/api/battle.dart';

enum BattleCommand { play, fold, pass, swap, rest }

const noPosition = 127;
final foldPositions = battleFoldPositions();

const deckTitles = ['破阵', '回镜', '灯织'];
const deckDescriptions = [
  '用轻牌穿过回响回收能量，再用沉槌追击或撞壁。',
  '用反镜反向引爆折点和回响，以锚定打断对手的路线。',
  '用折灯省下设点的能量，再用织机追向目标。',
];
const deckArtwork = [2, 5, 14];
const arenaNames = ['断层入口', '回声井', '震壁峡谷', '无昼熔炉'];
const arenaRules = [
  '撞中金色折点，下一张推进牌可以穿过留下的蓝色回响。',
  '每轮开始时，上一处焦痕上的回响会重新点亮。',
  '撞壁额外造成 2 点伤害。',
  '回响伤害从 3 点提高到 5 点。',
];

class BattleMove {
  const BattleMove(this.actor, this.command, this.card);
  final int actor;
  final BattleCommand command;
  final int? card;
}

abstract class BattleMatch extends ChangeNotifier {
  BattleView get view;
  int get seat;
  bool get solo => false;
  bool get handoff => false;
  bool get disconnected => false;
  bool get ownsTurn => view.turn == seat && !handoff && !disconnected;
  BattleMove? get lastMove;
  List<int> get forecast => const [];

  void uncover() {}
  void cover() {}
  Future<BattleView?> preview(BattleCommand command, int slot);
  Future<bool> issue(BattleCommand command, [int slot = 0]);
  Future<bool> stepRival() async => false;
}

class BattleArchive {
  BattleArchive(this.store);
  final SharedPreferencesAsync store;
  static const _maxMoves = 4096;

  String key(bool solo) =>
      'riftborn.fracture.v4.${solo ? 'expedition' : 'shared'}';

  Future<LocalBattle?> restore(bool solo) async {
    final raw = await store.getString(key(solo));
    if (raw == null) return null;
    if (raw.length > 65000) throw const FormatException('存档超出长度限制');
    final decoded = jsonDecode(raw);
    if (decoded is! List || decoded.length != 4) {
      throw const FormatException('存档格式错误');
    }
    final [int deckA, int deckB, int seed, List<Object?> history] = decoded;
    if (deckA < 0 ||
        deckA >= deckTitles.length ||
        deckB < 0 ||
        deckB >= deckTitles.length ||
        seed < 0 ||
        seed > 0xffffffff ||
        history.length > _maxMoves) {
      throw const FormatException('存档参数错误');
    }
    final engine = newRiftBattle(
      solo: solo,
      deckA: deckA,
      deckB: deckB,
      seed: seed,
    );
    final moves = <List<int>>[];
    try {
      for (final (revision, item) in history.indexed) {
        if (item case [int seat, int command, int slot]
            when seat >= 0 &&
                seat <= 1 &&
                command >= 0 &&
                command < BattleCommand.values.length &&
                slot >= 0 &&
                slot <= 29) {
          if (engine.apply(
            seat: seat,
            command: command,
            slot: slot,
            revision: revision,
          )) {
            moves.add([seat, command, slot]);
            continue;
          }
        }
        throw const FormatException('存档动作无效');
      }
      return LocalBattle._(this, engine, solo, deckA, deckB, seed, moves);
    } catch (_) {
      engine.dispose();
      rethrow;
    }
  }

  Future<LocalBattle> create(bool solo, int deckA, int deckB) async {
    final seed = Random.secure().nextInt(1 << 32);
    await _write(solo, deckA, deckB, seed, const []);
    return LocalBattle._(
      this,
      newRiftBattle(solo: solo, deckA: deckA, deckB: deckB, seed: seed),
      solo,
      deckA,
      deckB,
      seed,
      [],
    );
  }

  Future<void> _write(
    bool solo,
    int a,
    int b,
    int seed,
    List<List<int>> history,
  ) => store.setString(key(solo), jsonEncode([a, b, seed, history]));
}

class LocalBattle extends BattleMatch {
  LocalBattle._(
    this._archive,
    this._engine,
    this.solo,
    this._a,
    this._b,
    this._seed,
    this._history,
  ) : _covered = !solo {
    _view = _engine.view(viewer: solo ? 0 : 255);
  }

  final BattleArchive _archive;
  final RiftBattle _engine;
  final int _a, _b, _seed;
  final List<List<int>> _history;
  bool _covered;
  bool _writing = false, _disposed = false;
  late BattleView _view;

  @override
  final bool solo;
  @override
  BattleView get view => _view;
  @override
  int get seat => solo ? 0 : _view.turn;
  @override
  bool get handoff => _covered && view.phase == BattlePhase.fighting;
  @override
  BattleMove? lastMove;
  @override
  List<int> get forecast => _engine.aiMove(forecast: true);

  void _refresh() {
    _view = _engine.view(viewer: _covered ? 255 : seat);
    notifyListeners();
  }

  @override
  void uncover() {
    if (!handoff) return;
    _covered = false;
    _refresh();
  }

  @override
  void cover() {
    if (solo || _covered || view.phase != BattlePhase.fighting) return;
    _covered = true;
    _refresh();
  }

  @override
  Future<BattleView?> preview(BattleCommand command, int slot) async => ownsTurn
      ? _engine.preview(seat: seat, command: command.index, slot: slot)
      : null;

  @override
  Future<bool> issue(BattleCommand command, [int slot = 0]) async {
    if (!ownsTurn) return false;
    return _commit(seat, command, slot);
  }

  @override
  Future<bool> stepRival() async {
    if (_disposed || !solo || _view.turn != 1) return false;
    final move = _engine.aiMove(forecast: false);
    if (move.isEmpty) return false;
    return _commit(1, BattleCommand.values[move[0]], move[1]);
  }

  Future<bool> _commit(int actor, BattleCommand command, int slot) async {
    if (_disposed || _writing || _history.length >= BattleArchive._maxMoves) {
      return false;
    }
    final next = _engine.preview(
      seat: actor,
      command: command.index,
      slot: slot,
    );
    if (next == null) return false;
    final card = command == BattleCommand.play
        ? _engine.view(viewer: actor).hand[slot]
        : null;
    final record = [actor, command.index, slot];
    _writing = true;
    try {
      await _archive._write(solo, _a, _b, _seed, [..._history, record]);
      if (_disposed) return true;
      if (!_engine.apply(
        seat: actor,
        command: command.index,
        slot: slot,
        revision: view.revision,
      )) {
        throw StateError('无法提交已验证的动作');
      }
      _history.add(record);
      if (!solo && command == BattleCommand.pass) _covered = true;
      lastMove = BattleMove(actor, command, card);
      _refresh();
      return true;
    } finally {
      _writing = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _engine.dispose();
    super.dispose();
  }
}
