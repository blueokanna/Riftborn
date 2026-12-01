import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../duel/prints.dart' show bakeFoil, riftbornMark;
import '../render/fold_atlas.dart';
import '../src/rust/api/battle.dart';
import '../src/rust/frb_generated.dart';
import 'lan_match.dart';
import 'match.dart';
import 'presentation.dart';
import 'table.dart';

enum _Mode { solo, shared, nearby }

class BattleLobby extends StatefulWidget {
  const BattleLobby({super.key, this.store});
  final SharedPreferencesAsync? store;

  @override
  State<BattleLobby> createState() => _BattleLobbyState();
}

class _BattleLobbyState extends State<BattleLobby> {
  late final _archive = BattleArchive(widget.store ?? SharedPreferencesAsync());
  final _saved = <bool, LocalBattle>{};
  List<BattleCard>? _cards;
  FoldAtlas? _atlas;
  Future<FoldAtlas?>? _atlasWork;
  _Mode _mode = _Mode.solo;
  bool _busy = false;
  String? _status;
  int _first = 0, _second = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      if (!RustLib.instance.initialized) await RustLib.init();
      for (final solo in [true, false]) {
        try {
          final restored = await _archive.restore(solo);
          if (restored == null) continue;
          if (!mounted) {
            restored.dispose();
            return;
          }
          _saved[solo] = restored;
        } catch (error) {
          debugPrint('Battle archive: $error');
          _status = '有一份存档无法读取。开始新局可以继续游玩。';
        }
      }
      if (!mounted) return;
      setState(() => _cards = battleCatalog());
    } catch (error) {
      debugPrint('Battle initialization: $error');
      if (mounted) setState(() => _status = '规则引擎加载失败');
    }
  }

  Future<FoldAtlas?> _loadAtlas() => _atlasWork ??= bakeFoil().then((atlas) {
    if (!mounted) {
      atlas?.image.dispose();
      return null;
    }
    return _atlas = atlas;
  });

  @override
  void dispose() {
    for (final match in _saved.values) {
      match.dispose();
    }
    _atlas?.image.dispose();
    super.dispose();
  }

  Future<void> _open(BattleMatch match) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BattleTable(match: match, cards: _cards!, loadAtlas: _loadAtlas),
      ),
    );
    match.cover();
    if (mounted) setState(() {});
  }

  Future<void> _local(bool solo) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final previous = _saved[solo];
      if (previous != null && previous.view.phase != BattlePhase.ended) {
        final replace = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('替换当前存档？'),
            content: const Text('开始新局会覆盖这个模式的进度。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('开始新局'),
              ),
            ],
          ),
        );
        if (!mounted || replace != true) return;
      }
      final next = await _archive.create(solo, _first, _second);
      if (!mounted) {
        next.dispose();
        return;
      }
      previous?.dispose();
      _saved[solo] = next;
      _status = null;
      await _open(next);
    } catch (error) {
      debugPrint('New battle: $error');
      if (mounted) setState(() => _status = '无法写入存档。请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _nearby(bool host) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final match = await showDialog<BattleMatch>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _RoomDialog(deck: _first, host: host),
      );
      if (match == null) return;
      try {
        if (mounted) await _open(match);
      } finally {
        match.dispose();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = _cards;
    if (cards == null) {
      return Scaffold(
        body: Center(
          child: _status == null
              ? const CircularProgressIndicator()
              : FilledButton(
                  onPressed: () {
                    setState(() => _status = null);
                    unawaited(_load());
                  },
                  child: Text(_status!),
                ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1130),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Image(
                        image: riftbornMark,
                        width: 44,
                        height: 44,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '隙生',
                          style: TextStyle(
                            letterSpacing: 3,
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '牌谱',
                        onPressed: () => _catalog(cards),
                        icon: const Icon(Icons.style_outlined),
                      ),
                      IconButton(
                        tooltip: '战斗规则',
                        onPressed: () => showBattleRules(context),
                        icon: const Icon(Icons.help_outline),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < 680) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _hero(false),
                            const SizedBox(height: 16),
                            _controls(),
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: _hero(true)),
                          const SizedBox(width: 20),
                          Expanded(flex: 5, child: _controls()),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _hero(bool wide) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: SizedBox(
      height: wide ? 505 : 187,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ArenaArt(hero: true),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                stops: [.13, 1],
                colors: [Color(0x06100f19), Color(0xe3100f19)],
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: EdgeInsets.all(wide ? 33 : 19),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '回响',
                    style: TextStyle(
                      color: ivory,
                      fontSize: wide ? 46 : 29,
                      fontWeight: FontWeight.w900,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '击碎折点，追上回响。',
                    style: TextStyle(color: ivory, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _controls() {
    final solo = _mode == _Mode.solo;
    final saved = _mode == _Mode.nearby ? null : _saved[solo];
    final resume = saved != null && saved.view.phase != BattlePhase.ended;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_Mode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _Mode.solo, label: Text('单人远征')),
            ButtonSegment(value: _Mode.shared, label: Text('同屏对决')),
            ButtonSegment(value: _Mode.nearby, label: Text('双机离线')),
          ],
          selected: {_mode},
          onSelectionChanged: _busy
              ? null
              : (value) => setState(() => _mode = value.single),
        ),
        const SizedBox(height: 13),
        Text(switch (_mode) {
          _Mode.solo => '连续挑战四位对手。战后换牌或休整。',
          _Mode.shared => '轮流使用一台设备，交接时隐藏手牌。',
          _Mode.nearby => '两台设备连同一个 Wi-Fi 或热点。无需互联网。',
        }, style: const TextStyle(color: fog)),
        const SizedBox(height: 15),
        _decks(
          _mode == _Mode.shared ? '青弦牌组' : '起始牌组',
          _first,
          (value) => setState(() => _first = value),
        ),
        if (_mode == _Mode.shared) ...[
          const SizedBox(height: 11),
          _decks('赤弦牌组', _second, (value) => setState(() => _second = value)),
        ],
        const SizedBox(height: 14),
        if (_mode == _Mode.nearby) ...[
          FilledButton.icon(
            onPressed: _busy ? null : () => _nearby(true),
            icon: const Icon(Icons.wifi_tethering),
            label: const Text('建房'),
          ),
          OutlinedButton(
            onPressed: _busy ? null : () => _nearby(false),
            child: const Text('加入房间'),
          ),
        ] else ...[
          if (resume)
            FilledButton.icon(
              onPressed: _busy ? null : () => _open(saved),
              icon: const Icon(Icons.play_arrow),
              label: const Text('继续对局'),
            ),
          if (resume)
            OutlinedButton(
              onPressed: _busy ? null : () => _local(solo),
              child: const Text('另开新局'),
            )
          else
            FilledButton.icon(
              onPressed: _busy ? null : () => _local(solo),
              icon: const Icon(Icons.play_arrow),
              label: Text(solo ? '开始远征' : '开始对决'),
            ),
        ],
        if (_status != null)
          Text(_status!, style: const TextStyle(color: ember)),
      ],
    );
  }

  Widget _decks(String title, int selected, ValueChanged<int> change) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 7),
      Row(
        children: [
          for (final (index, name) in deckTitles.indexed)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: index == deckTitles.length - 1 ? 0 : 6,
                ),
                child: ChoiceChip(
                  label: Text(name),
                  selected: index == selected,
                  showCheckmark: false,
                  avatar: CircleAvatar(
                    backgroundImage: BattleArt.imageFor(deckArtwork[index]),
                  ),
                  onSelected: _busy ? null : (_) => change(index),
                ),
              ),
            ),
        ],
      ),
      Text(
        deckDescriptions[selected],
        style: const TextStyle(color: fog, fontSize: 12),
      ),
    ],
  );

  void _catalog(List<BattleCard> cards) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('牌谱')),
        body: GridView.builder(
          padding: const EdgeInsets.all(15),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 180,
            mainAxisExtent: 174,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: cards.length,
          itemBuilder: (context, id) => ImageCard(
            id: id,
            card: cards[id],
            onTap: () => cardDetail(context, cards[id], id, _loadAtlas),
          ),
        ),
      ),
    ),
  );
}

class _RoomDialog extends StatefulWidget {
  const _RoomDialog({required this.deck, required this.host});
  final int deck;
  final bool host;

  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  final _input = TextEditingController();
  LocalRoom? _room;
  InternetAddress? _address;
  String? _error;
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    if (widget.host) unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final room = await LocalRoom.open(widget.deck);
      if (!mounted) {
        room.close();
        return;
      }
      setState(() {
        _room = room;
        _address = room.addresses.first;
      });
      final game = await room.ready;
      if (game == null) return;
      if (mounted) {
        Navigator.pop(context, game);
      } else {
        game.dispose();
      }
    } catch (error) {
      debugPrint('Open room: $error');
      if (mounted) setState(() => _error = '无法监听局域网。请检查本地网络和系统权限。');
    }
  }

  Future<void> _join() async {
    if (_connecting) return;
    setState(() {
      _error = null;
      _connecting = true;
    });
    try {
      final invite = LocalInvite.parse(_input.text);
      final game = await GuestBattle.join(invite, widget.deck);
      if (mounted) {
        Navigator.pop(context, game);
      } else {
        game.dispose();
      }
    } on FormatException {
      if (mounted) setState(() => _error = '请粘贴完整的 RB4 邀请。');
    } catch (error) {
      debugPrint('Join room: $error');
      if (mounted) setState(() => _error = '连接失败。检查两台设备是否在同一局域网，以及房间是否仍在等待。');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _room?.close();
    super.dispose();
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _InviteScanner()),
    );
    if (code == null || !mounted) return;
    _input.text = code;
    await _join();
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final address = _address;
    final code = room == null || address == null
        ? null
        : room.invite(address).code;
    return PopScope(
      canPop: !_connecting,
      child: AlertDialog(
        title: Text(widget.host ? '等待另一台设备' : '加入离线房间'),
        content: SizedBox(
          width: 370,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.host) ...[
                  if (code != null) ...[
                    if (room!.addresses.length > 1)
                      DropdownButton<InternetAddress>(
                        value: address,
                        isExpanded: true,
                        items: [
                          for (final option in room.addresses)
                            DropdownMenuItem(
                              value: option,
                              child: Text(option.address),
                            ),
                        ],
                        onChanged: (option) =>
                            setState(() => _address = option),
                      ),
                    Center(
                      child: QrImageView(
                        data: code,
                        size: 155,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text('让对方在「加入房间」里扫码，或粘贴下方邀请。'),
                    const SizedBox(height: 5),
                    SelectableText(
                      code,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: code)),
                      icon: const Icon(Icons.copy),
                      label: const Text('复制邀请'),
                    ),
                  ] else if (_error == null)
                    const Center(child: CircularProgressIndicator()),
                ] else ...[
                  if (Platform.isAndroid || Platform.isIOS)
                    OutlinedButton.icon(
                      onPressed: _connecting ? null : _scan,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('扫描邀请'),
                    ),
                  TextField(
                    controller: _input,
                    enabled: !_connecting,
                    maxLength: 90,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(labelText: 'RB4 邀请'),
                    onSubmitted: (_) => _join(),
                  ),
                  if (_connecting) const LinearProgressIndicator(),
                ],
                if (_error != null)
                  Text(_error!, style: const TextStyle(color: ember)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _connecting ? null : () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
          if (!widget.host)
            FilledButton(
              onPressed: _connecting ? null : _join,
              child: const Text('连接'),
            ),
        ],
      ),
    );
  }
}

class _InviteScanner extends StatefulWidget {
  const _InviteScanner();

  @override
  State<_InviteScanner> createState() => _InviteScannerState();
}

class _InviteScannerState extends State<_InviteScanner> {
  bool _captured = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('扫描房间二维码')),
    body: MobileScanner(
      errorBuilder: (context, error, child) =>
          const Center(child: Text('相机不可用。返回后仍可粘贴邀请。')),
      onDetect: (capture) {
        if (_captured || !mounted) return;
        for (final barcode in capture.barcodes) {
          final value = barcode.rawValue;
          if (value == null || barcode.format != BarcodeFormat.qrCode) continue;
          try {
            LocalInvite.parse(value);
          } on FormatException {
            continue;
          }
          _captured = true;
          Navigator.pop(context, value);
          return;
        }
      },
    ),
  );
}
