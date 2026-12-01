import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../src/rust/api/battle.dart';
import '../src/rust/api/local_identity.dart';
import 'lan_wire.dart';
import 'match.dart';

const _timeout = Duration(seconds: 8);
const _protocol = 4;

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}

class LocalInvite {
  LocalInvite(this.address, this.port, this.fingerprint, this.secret);
  final InternetAddress address;
  final int port;
  final List<int> fingerprint, secret;

  String get code =>
      'RB$_protocol-${base64UrlEncode([...address.rawAddress, port >> 8, port & 255, ...fingerprint, ...secret]).replaceAll('=', '')}';

  factory LocalInvite.parse(String input) {
    final code = input.trim();
    if (!RegExp('^RB$_protocol-[A-Za-z0-9_-]{72}\$').hasMatch(code)) {
      throw const FormatException('邀请格式错误');
    }
    final bytes = base64Url.decode(code.substring(4));
    final address = InternetAddress.fromRawAddress(
      Uint8List.sublistView(bytes, 0, 4),
    );
    final port = bytes[4] * 256 + bytes[5];
    if (port == 0 || bytes[0] == 0 || bytes[0] >= 224) {
      throw const FormatException('房间地址无效');
    }
    return LocalInvite(address, port, bytes.sublist(6, 38), bytes.sublist(38));
  }
}

class LocalRoom {
  LocalRoom._(
    this._listener,
    this.addresses,
    this._fingerprint,
    this._secret,
    this._deck,
  ) {
    _listener.listen(
      _accept,
      onError: (Object error) {
        // Dart reports individual failed TLS handshakes on the listener stream.
        if (error is! TlsException) _fail(error);
      },
      onDone: close,
    );
  }

  final SecureServerSocket _listener;
  final List<InternetAddress> addresses;
  final List<int> _fingerprint, _secret;
  final int _deck;
  final _result = Completer<HostBattle?>();
  final _pending = <FrameChannel>{};
  bool _closed = false;

  Future<HostBattle?> get ready => _result.future;

  static Future<LocalRoom> open(int deck, {InternetAddress? bind}) async {
    final interfaces = bind != null
        ? const <NetworkInterface>[]
        : await NetworkInterface.list(type: InternetAddressType.IPv4);
    final addresses = bind != null
        ? [bind]
        : [
            for (final interface in interfaces)
              ...interface.addresses.where((address) => !address.isLinkLocal),
            for (final interface in interfaces)
              ...interface.addresses.where((address) => address.isLinkLocal),
          ];
    if (addresses.isEmpty) throw const SocketException('未找到本地 IPv4 地址');
    final identity = newLocalIdentity();
    if (identity == null) throw StateError('无法为房间签发临时证书');
    final context = SecurityContext()
      ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2
      ..useCertificateChainBytes(utf8.encode(identity.certificate))
      ..usePrivateKeyBytes(utf8.encode(identity.privateKey));
    final server = await SecureServerSocket.bind(
      bind ?? InternetAddress.anyIPv4,
      0,
      context,
      backlog: 4,
    );
    final random = Random.secure();
    return LocalRoom._(
      server,
      addresses,
      sha256.convert(identity.der).bytes,
      List.generate(16, (_) => random.nextInt(256)),
      deck,
    );
  }

  LocalInvite invite(InternetAddress address) =>
      LocalInvite(address, _listener.port, _fingerprint, _secret);

  void _accept(SecureSocket socket) {
    if (_closed || _pending.length >= 4) {
      socket.destroy();
      return;
    }
    final channel = FrameChannel(socket);
    _pending.add(channel);
    final timer = Timer(_timeout, channel.close);
    channel.onClose = () {
      timer.cancel();
      _pending.remove(channel);
    };
    channel.onPacket = (packet) {
      final token = packet['token'];
      if (packet['type'] != 'hello' ||
          packet['version'] != _protocol ||
          token is! String ||
          token.length != 24 ||
          !_sameBytes(base64Url.decode(token), _secret)) {
        channel.close();
        return;
      }
      final deck = wireInt(packet['deck'], 0, deckTitles.length - 1);
      final host = HostBattle._(channel, _deck, deck);
      timer.cancel();
      _pending.remove(channel);
      _result.complete(host);
      close();
    };
  }

  void _fail(Object error) {
    if (!_result.isCompleted) _result.completeError(error);
    close();
  }

  void close() {
    if (_closed) return;
    _closed = true;
    unawaited(_listener.close());
    for (final channel in _pending.toList()) {
      channel.close();
    }
    if (!_result.isCompleted) _result.complete(null);
  }
}

class HostBattle extends BattleMatch {
  HostBattle._(this._channel, int deck, int guestDeck)
    : _engine = newRiftBattle(
        solo: false,
        deckA: deck,
        deckB: guestDeck,
        seed: Random.secure().nextInt(1 << 32),
      ) {
    _view = _engine.view(viewer: 0);
    _channel.onClose = notifyListeners;
    _channel.onPacket = _receive;
    _channel.send({
      'type': 'welcome',
      'version': _protocol,
      'view': packView(_engine.view(viewer: 1)),
    });
  }

  final FrameChannel _channel;
  final RiftBattle _engine;
  late BattleView _view;
  @override
  BattleMove? lastMove;
  @override
  BattleView get view => _view;
  @override
  int get seat => 0;
  @override
  bool get disconnected => _channel.closed;

  BattleView? _preview(int actor, BattleCommand command, int slot) =>
      _engine.preview(seat: actor, command: command.index, slot: slot);

  @override
  Future<BattleView?> preview(BattleCommand command, int slot) async =>
      ownsTurn ? _preview(seat, command, slot) : null;

  @override
  Future<bool> issue(BattleCommand command, [int slot = 0]) async =>
      ownsTurn && _submit(seat, command, slot, null);

  bool _submit(int actor, BattleCommand command, int slot, int? request) {
    final before = _engine.view(viewer: actor);
    if (!_engine.apply(
      seat: actor,
      command: command.index,
      slot: slot,
      revision: before.revision,
    )) {
      return false;
    }
    final move = BattleMove(
      actor,
      command,
      command == BattleCommand.play ? before.hand[slot] : null,
    );
    lastMove = move;
    _view = _engine.view(viewer: 0);
    _channel.send({
      'type': 'state',
      'id': request,
      'move': packMove(move),
      'view': packView(_engine.view(viewer: 1)),
    });
    notifyListeners();
    return true;
  }

  void _receive(Packet packet) {
    final id = wireInt(packet['id'], 0, 0x7fffffff);
    final revision = wireInt(packet['revision'], 0, 1024);
    final command = BattleCommand
        .values[wireInt(packet['command'], 0, BattleCommand.pass.index)];
    final slot = wireInt(packet['slot'], 0, switch (command) {
      BattleCommand.fold => foldPositions.length - 1,
      BattleCommand.play => 4,
      _ => 0,
    });
    switch (packet['type']) {
      case 'preview':
        final result = revision == view.revision
            ? _preview(1, command, slot)
            : null;
        _channel.send({
          'type': 'reply',
          'id': id,
          'view': result == null ? null : packView(result),
        });
      case 'submit':
        if (revision != view.revision || !_submit(1, command, slot, id)) {
          _channel.send({'type': 'reply', 'id': id, 'view': null});
        }
      default:
        _channel.close();
    }
  }

  @override
  void dispose() {
    _channel.onClose = null;
    _channel.close();
    _engine.dispose();
    super.dispose();
  }
}

class GuestBattle extends BattleMatch {
  GuestBattle._(this._channel, this._view) {
    _channel.onPacket = _receive;
    _channel.onClose = () {
      for (final request in _requests.values) {
        request.complete(null);
      }
      _requests.clear();
      notifyListeners();
    };
  }

  final FrameChannel _channel;
  BattleView _view;
  int _nextRequest = 0;
  final _requests = <int, Completer<BattleView?>>{};
  @override
  BattleView get view => _view;
  @override
  BattleMove? lastMove;
  @override
  int get seat => 1;
  @override
  bool get disconnected => _channel.closed;

  static Future<GuestBattle> join(LocalInvite invite, int deck) async {
    final socket = await SecureSocket.connect(
      invite.address,
      invite.port,
      context: SecurityContext(withTrustedRoots: false)
        ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2,
      onBadCertificate: (certificate) =>
          _sameBytes(sha256.convert(certificate.der).bytes, invite.fingerprint),
      timeout: _timeout,
    );
    final peer = socket.peerCertificate;
    if (peer == null ||
        !_sameBytes(sha256.convert(peer.der).bytes, invite.fingerprint)) {
      socket.destroy();
      throw const HandshakeException('证书与邀请不匹配');
    }
    final channel = FrameChannel(socket);
    final ready = Completer<GuestBattle>();
    channel.onClose = () {
      if (!ready.isCompleted) {
        ready.completeError(const SocketException('房间已关闭或邀请无效'));
      }
    };
    channel.onPacket = (packet) {
      if (packet['type'] != 'welcome' || packet['version'] != _protocol) {
        throw const FormatException();
      }
      ready.complete(GuestBattle._(channel, unpackView(packet['view'])));
    };
    channel.send({
      'type': 'hello',
      'version': _protocol,
      'token': base64UrlEncode(invite.secret),
      'deck': deck,
    });
    try {
      return await ready.future.timeout(_timeout);
    } catch (_) {
      channel.close();
      rethrow;
    }
  }

  void _receive(Packet packet) {
    final raw = packet['view'];
    final update = raw == null ? null : unpackView(raw);
    switch (packet['type']) {
      case 'state':
        if (update == null || update.revision != _view.revision + 1) {
          throw const FormatException();
        }
        lastMove = unpackMove(packet['move']);
        _view = update;
        notifyListeners();
      case 'reply':
        break;
      default:
        throw const FormatException();
    }
    final id = packet['id'];
    if (id != null) {
      _requests.remove(wireInt(id, 0, 0x7fffffff))?.complete(update);
    }
  }

  Future<BattleView?> _request(
    String type,
    BattleCommand command,
    int slot,
  ) async {
    if (!ownsTurn || _requests.length >= 5) return null;
    final id = _nextRequest++;
    final result = Completer<BattleView?>();
    _requests[id] = result;
    try {
      _channel.send({
        'type': type,
        'id': id,
        'revision': view.revision,
        'command': command.index,
        'slot': slot,
      });
      return await result.future.timeout(
        _timeout,
        onTimeout: () {
          _channel.close();
          return null;
        },
      );
    } finally {
      _requests.remove(id);
    }
  }

  @override
  Future<BattleView?> preview(BattleCommand command, int slot) =>
      _request('preview', command, slot);

  @override
  Future<bool> issue(BattleCommand command, [int slot = 0]) async =>
      (await _request('submit', command, slot)) != null;

  @override
  void dispose() {
    _channel.close();
    super.dispose();
  }
}
