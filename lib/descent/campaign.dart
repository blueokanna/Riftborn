import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../src/rust/api/descent.dart';

const noCell = 255;

class DescentArchive {
  DescentArchive(this.store, {this.storageKey = key});

  final SharedPreferencesAsync store;
  final String storageKey;
  Future<void> _pending = Future.value();
  static const key = 'riftborn.descent.v1.run';

  Future<Campaign?> restore() async {
    await _pending;
    final raw = await store.getString(storageKey);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    final (seed, kit, log, echo) = switch (decoded) {
      [int seed, int kit, List<Object?> log] => (seed, kit, log, 0),
      [int seed, int kit, List<Object?> log, int echo] => (
        seed,
        kit,
        log,
        echo,
      ),
      _ => throw const FormatException('远征存档无效'),
    };
    if (seed >= 0 &&
        seed <= 0xffffffff &&
        kit >= 0 &&
        kit < 2 &&
        log.length <= 65535 &&
        echo >= 0 &&
        echo < DescentEcho.values.length) {
      final engine = newDescentWithEcho(
        seed: seed,
        kit: kit,
        echo: DescentEcho.values[echo],
      );
      final moves = <List<int>>[];
      try {
        for (final item in log) {
          if (item case [int command, int argument, int target]
              when command >= 0 &&
                  command < DescentCommand.values.length &&
                  argument >= 0 &&
                  argument <= noCell &&
                  target >= 0 &&
                  target <= noCell) {
            if (engine.apply(
              command: DescentCommand.values[command],
              argument: argument,
              target: target,
            )) {
              moves.add([command, argument, target]);
              continue;
            }
          }
          throw const FormatException('远征动作无效');
        }
        return Campaign._(this, engine, moves);
      } catch (_) {
        engine.dispose();
        rethrow;
      }
    }
    throw const FormatException('远征存档无效');
  }

  Future<Campaign> create(
    int kit, {
    int? seed,
    DescentEcho echo = DescentEcho.sweep,
  }) async {
    final engine = newDescentWithEcho(
      seed: seed ?? Random.secure().nextInt(1 << 32),
      kit: kit,
      echo: echo,
    );
    final campaign = Campaign._(this, engine, []);
    try {
      await _write(campaign.view, const []);
      return campaign;
    } catch (_) {
      campaign.dispose();
      rethrow;
    }
  }

  Future<void> _write(DescentView view, List<List<int>> moves) {
    final data = jsonEncode([view.seed, view.kit, moves, view.echo.index]);
    final result = _pending.then((_) => store.setString(storageKey, data));
    _pending = result.catchError((Object _) {});
    return result;
  }
}

class Campaign extends ChangeNotifier {
  Campaign._(this._archive, this._engine, this._moves, {this.drill})
    : view = _engine.snapshot();

  factory Campaign.practice(TacticalDrill drill) =>
      Campaign._(null, newDescentDrill(drill: drill.index), [], drill: drill);

  final DescentArchive? _archive;
  final Descent _engine;
  final List<List<int>> _moves;
  final TacticalDrill? drill;
  final _forecasts = <(DescentCommand, int, int), DescentView?>{};
  final _responses = <(DescentCommand, int, int), DescentView?>{};
  DescentView view;
  bool saveFailed = false;
  bool _closed = false;
  int _lastWrite = 0;

  bool get finished =>
      drill?.result(view) != null ||
      view.phase == DescentPhase.won ||
      view.phase == DescentPhase.lost;

  List<int> targets(int slot) => _engine.targets(slot: slot);

  DescentView? forecast(
    DescentCommand command, [
    int argument = noCell,
    int target = noCell,
  ]) => _forecasts.putIfAbsent(
    (command, argument, target),
    () => _engine.preview(command: command, argument: argument, target: target),
  );

  DescentView? response(
    DescentCommand command, [
    int argument = noCell,
    int target = noCell,
  ]) => _responses.putIfAbsent(
    (command, argument, target),
    () => _engine.previewResponse(
      command: command,
      argument: argument,
      target: target,
    ),
  );

  bool apply(
    DescentCommand command, [
    int argument = noCell,
    int target = noCell,
  ]) {
    if (finished ||
        !_engine.apply(command: command, argument: argument, target: target)) {
      return false;
    }
    view = _engine.snapshot();
    _forecasts.clear();
    _responses.clear();
    if (_archive != null) {
      _moves.add([command.index, argument, target]);
      save();
    }
    notifyListeners();
    return true;
  }

  void save() {
    final archive = _archive;
    if (archive == null) return;
    final write = ++_lastWrite;
    archive
        ._write(view, _moves)
        .then(
          (_) => _saveStatus(write, false),
          onError: (Object error) {
            debugPrint('Descent archive: $error');
            _saveStatus(write, true);
          },
        );
  }

  void _saveStatus(int write, bool failed) {
    if (!_closed && write == _lastWrite && saveFailed != failed) {
      saveFailed = failed;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _closed = true;
    _engine.dispose();
    super.dispose();
  }
}

enum TacticalDrill {
  charge('双门导流', '第一回合把猎犬送离中线，触发回能，并保留至少 3 能量。'),
  sweep('横波双击', '第一回合用一次折返，让横波同时击倒猎犬和炮手。'),
  ward('壁垒挡击', '推动猎犬穿门并折返，再无伤通过敌方回合。'),
  collision('裂门对撞', '第一回合用牵索把猎犬拉进门，利用被占据的出口击倒两名敌人。');

  const TacticalDrill(this.title, this.goal);
  final String title;
  final String goal;

  bool? result(DescentView view) {
    if (view.phase == DescentPhase.lost) return false;
    if (view.round > 1) {
      return this == ward && view.echoUses == 1 && view.hp == view.maxHp;
    }
    if (view.phase != DescentPhase.fight) {
      return view.enemies.isEmpty &&
          switch (this) {
            sweep => view.echoUses == 1,
            collision => view.refund,
            _ => false,
          };
    }
    if (this == charge &&
        view.refund &&
        view.energy >= 3 &&
        view.enemies.any((enemy) => enemy.kind == 0 && enemy.cell % 3 != 1)) {
      return true;
    }
    return null;
  }
}

class DailyShift {
  DailyShift(DateTime now)
    : day = DateTime.utc(now.toUtc().year, now.toUtc().month, now.toUtc().day);

  final DateTime day;
  int get _ordinal => day.difference(DateTime.utc(1970)).inDays;
  int get seed => day.year * 10000 + day.month * 100 + day.day;
  int get kit => _ordinal % 2;
  DescentEcho get echo =>
      DescentEcho.values[_ordinal % DescentEcho.values.length];
  String get label => day.toIso8601String().substring(0, 10);
}
