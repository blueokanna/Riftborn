import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../src/rust/api/battle.dart';
import 'match.dart';

typedef Packet = Map<String, dynamic>;

class FrameChannel {
  FrameChannel(this._socket) {
    unawaited(
      _socket.done.then<void>((_) {}, onError: (Object error) => close()),
    );
    _socket.listen(
      _read,
      onDone: close,
      onError: (Object _) => close(),
      cancelOnError: true,
    );
  }

  final SecureSocket _socket;
  static const _limit = 4096;
  final _frame = Uint8List(_limit);
  int _size = 0;
  bool closed = false;
  void Function(Packet)? onPacket;
  void Function()? onClose;
  final _clock = Stopwatch()..start();
  int _rate = 0;

  void _read(Uint8List bytes) {
    try {
      for (final byte in bytes) {
        if (closed) break;
        if (byte == 10) {
          if (_clock.elapsedMilliseconds >= 1000) {
            _clock.reset();
            _rate = 0;
          }
          if (++_rate > 40) throw const FormatException();
          final json = jsonDecode(
            utf8.decode(Uint8List.sublistView(_frame, 0, _size)),
          );
          _size = 0;
          if (json is! Packet) throw const FormatException();
          onPacket?.call(json);
        } else {
          if (_size == _limit) throw const FormatException();
          _frame[_size++] = byte;
        }
      }
    } catch (_) {
      close();
    }
  }

  void send(Packet packet) {
    if (closed) return;
    final bytes = utf8.encode(jsonEncode(packet));
    if (bytes.length > _limit) throw StateError('局域网数据帧过长');
    _socket.add(bytes);
    _socket.add(const [10]);
  }

  void close() {
    if (closed) return;
    closed = true;
    _socket.destroy();
    onClose?.call();
    onClose = null;
    onPacket = null;
  }
}

int wireInt(Object? value, int min, int max) {
  if (value is int && value >= min && value <= max) return value;
  throw const FormatException('局域网数据无效');
}

List<int> _numbers(
  Object? value,
  int min,
  int max,
  int length, {
  int minLength = 0,
}) {
  if (value is! List || value.length > length || value.length < minLength) {
    throw const FormatException();
  }
  return value.map((item) => wireInt(item, min, max)).toList(growable: false);
}

List<Object> packView(BattleView view) => [
  view.phase.index,
  view.revision,
  view.stage,
  view.round,
  view.turn,
  view.pressure,
  view.hp,
  view.maxHp,
  view.shield,
  view.anchor,
  view.energy,
  view.hand,
  view.deck,
  view.winner,
  view.fracture,
  view.fold,
  view.tip,
  view.strike,
  view.scar,
  view.echo,
  view.echoRefundUsed,
  view.echoTip,
  view.echoStrike,
];

BattleView unpackView(Object? value) {
  if (value is! List || value.length != 23) throw const FormatException();
  final turn = wireInt(value[4], 0, 1);
  final hp = _numbers(value[6], 0, 40, 2, minLength: 2);
  final maxHp = _numbers(value[7], 40, 40, 2, minLength: 2);
  final hand = _numbers(value[11], 0, 17, turn == 1 ? 5 : 0);
  final pressure = wireInt(value[5], -11, 11);
  final fracture = wireInt(value[14], -1, 1);
  final fold = wireInt(value[15], -9, noPosition);
  final tip = value[16] == noPosition
      ? noPosition
      : wireInt(value[16], -12, 12);
  final strike = wireInt(value[17], 0, 12);
  final scar = wireInt(value[18], -9, noPosition);
  final echo = value[19];
  final refundUsed = value[20];
  final echoTip = wireInt(value[21], -9, noPosition);
  final echoStrike = wireInt(value[22], 0, 3);
  final wall = tip.abs() == 12;
  if ((fold != noPosition && !foldPositions.contains(fold)) ||
      (scar != noPosition && (!foldPositions.contains(scar) || scar == fold)) ||
      fold == pressure ||
      echo is! bool ||
      refundUsed is! bool ||
      (echo && scar == noPosition) ||
      (echoStrike == 0
          ? echoTip != noPosition
          : echoStrike != 3 ||
                !foldPositions.contains(echoTip) ||
                tip == noPosition) ||
      (wall
          ? pressure != (fold == 0 ? tip.sign : 0) || strike < 2 || strike > 5
          : strike > 0 &&
                (scar != tip || !foldPositions.contains(tip) || strike < 3)) ||
      ((fracture >= 0) != (strike > 0 || echoStrike > 0))) {
    throw const FormatException();
  }
  return BattleView(
    phase:
        BattlePhase.values[wireInt(value[0], 0, BattlePhase.values.length - 1)],
    revision: wireInt(value[1], 0, 1024),
    stage: wireInt(value[2], 0, 0),
    round: wireInt(value[3], 1, 20),
    turn: turn,
    pressure: pressure,
    hp: Int16List.fromList(hp),
    maxHp: Int16List.fromList(maxHp),
    shield: Int16List.fromList(_numbers(value[8], 0, 40, 2, minLength: 2)),
    anchor: Int16List.fromList(_numbers(value[9], 0, 30, 2, minLength: 2)),
    energy: wireInt(value[10], 0, 3),
    hand: Uint8List.fromList(hand),
    deck: Uint8List.fromList(_numbers(value[12], 0, 17, 10, minLength: 10)),
    rewards: Uint8List(0),
    rival: '赤弦',
    winner: wireInt(value[13], -1, 2),
    fracture: fracture,
    fold: fold,
    tip: tip,
    strike: strike,
    scar: scar,
    echo: echo,
    echoRefundUsed: refundUsed,
    echoTip: echoTip,
    echoStrike: echoStrike,
  );
}

List<int> packMove(BattleMove move) => [
  move.actor,
  move.command.index,
  move.card ?? -1,
];

BattleMove unpackMove(Object? value) {
  if (value is! List || value.length != 3) throw const FormatException();
  final command =
      BattleCommand.values[wireInt(value[1], 0, BattleCommand.pass.index)];
  return BattleMove(
    wireInt(value[0], 0, 1),
    command,
    command == BattleCommand.play ? wireInt(value[2], 0, 17) : null,
  );
}
