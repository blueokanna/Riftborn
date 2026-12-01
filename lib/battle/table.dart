import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../render/fold_atlas.dart';
import '../src/rust/api/battle.dart';
import 'fracture_field.dart';
import 'match.dart';
import 'presentation.dart';

class BattleTable extends StatefulWidget {
  const BattleTable({
    super.key,
    required this.match,
    required this.cards,
    required this.loadAtlas,
  });
  final BattleMatch match;
  final List<BattleCard> cards;
  final Future<FoldAtlas?> Function() loadAtlas;

  @override
  State<BattleTable> createState() => _BattleTableState();
}

class _BattleTableState extends State<BattleTable>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    value: 1,
  );
  BattleMatch get _match => widget.match;
  late BattleView _view = _match.view;
  late BattleView _before = _view;
  late List<int> _forecast = _match.forecast;
  BattleView? _preview;
  BattleMove? _move;
  final _updates = Queue<(BattleView, BattleMove?)>();
  int? _selected, _reward, _foldSlot;
  bool _choosingFold = false;
  bool _saving = false, _visible = true, _retry = false;
  String? _error;
  Timer? _enemyTimer;
  int _selectionVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _view = _match.view;
    _before = _view;
    _forecast = _match.forecast;
    _motion.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (!mounted) return;
        if (_updates.isEmpty) {
          setState(() {});
          _scheduleRival();
        } else {
          _advanceVisual();
        }
      }
    });
    _match.addListener(_changed);
    _scheduleRival();
  }

  @override
  void dispose() {
    _enemyTimer?.cancel();
    _match.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (!_visible) {
      _match.cover();
      _enemyTimer?.cancel();
      _motion.stop();
    } else {
      if (_motion.value < 1) _motion.forward();
      _advanceVisual();
      _scheduleRival();
    }
  }

  void _changed() {
    final next = _match.view;
    final latest = _updates.isEmpty ? _view : _updates.last.$1;
    if (next.revision > latest.revision) {
      _updates.add((next, _match.lastMove));
      _advanceVisual();
      return;
    }
    setState(() {
      if (_updates.isEmpty) _view = next;
      if (_match.handoff || _match.disconnected) _clearSelection();
    });
    _scheduleRival();
  }

  void _advanceVisual() {
    if (_motion.value < 1 || _updates.isEmpty) return;
    while (_updates.isNotEmpty) {
      final (next, move) = _updates.removeFirst();
      setState(() {
        _before = _view;
        _view = next;
        _move = move;
        _forecast = _match.forecast;
        _reward = null;
        _clearSelection();
      });
      if (_visible &&
          !MediaQuery.disableAnimationsOf(context) &&
          (move?.command == BattleCommand.play ||
              move?.command == BattleCommand.fold)) {
        _motion.duration = Duration(
          milliseconds: switch (next) {
            BattleView(strike: > 0, echoStrike: > 0) => 620,
            BattleView(strike: > 0) || BattleView(echoStrike: > 0) => 480,
            BattleView(tip: noPosition) => 250,
            _ => 300,
          },
        );
        _motion.forward(from: 0);
        return;
      }
    }
    _scheduleRival();
  }

  void _clearSelection() {
    _selected = null;
    _foldSlot = null;
    _choosingFold = false;
    _preview = null;
    _selectionVersion++;
  }

  void _scheduleRival() {
    _enemyTimer?.cancel();
    if (!mounted ||
        !_visible ||
        _saving ||
        _retry ||
        !_match.solo ||
        _view.turn != 1 ||
        _view.phase != BattlePhase.fighting ||
        _motion.isAnimating) {
      return;
    }
    _enemyTimer = Timer(
      const Duration(milliseconds: 140),
      () => _run(_match.stepRival),
    );
  }

  Future<void> _select(BattleCommand command, int slot) async {
    final isCard = command == BattleCommand.play;
    final sequence = ++_selectionVersion;
    setState(() {
      _selected = isCard ? slot : null;
      _foldSlot = isCard ? null : slot;
      _choosingFold = !isCard;
      _preview = null;
      _error = null;
    });
    if (isCard && widget.cards[_view.hand[slot]].cost > _view.energy) return;
    try {
      final next = await _match.preview(command, slot);
      if (mounted && sequence == _selectionVersion) {
        setState(() => _preview = next);
      }
    } catch (error) {
      debugPrint('Battle preview: $error');
      if (mounted && sequence == _selectionVersion) {
        setState(() => _error = '暂时无法预览，再点一次重试。');
      }
    }
  }

  Future<void> _run(Future<bool> Function() action) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
      _retry = false;
    });
    try {
      if (!await action() && mounted && !_match.disconnected) {
        setState(() => _error = '这一步未能提交，场上状态未改变。');
      }
    } catch (error) {
      debugPrint('Battle move: $error');
      if (mounted) {
        setState(() {
          _error = '无法写入对局，重试后继续。';
          _retry = _match.solo && _view.turn == 1;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
        _scheduleRival();
      }
    }
  }

  bool get _ready =>
      _match.ownsTurn && !_saving && _motion.value == 1 && _updates.isEmpty;
  String _name(int seat) => seat == 0 ? '青弦' : _view.rival;

  VoidCallback? get _confirmation {
    if (!_ready || _preview == null) return null;
    final command = _choosingFold ? BattleCommand.fold : BattleCommand.play;
    final slot = _choosingFold ? _foldSlot : _selected;
    return slot == null ? null : () => _run(() => _match.issue(command, slot));
  }

  Widget _withShortcuts(Widget child) => CallbackShortcuts(
    bindings: {
      for (final (slot, key) in const [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
      ].indexed)
        SingleActivator(key): () {
          if (_ready &&
              _view.phase == BattlePhase.fighting &&
              slot < _view.hand.length) {
            _select(BattleCommand.play, slot);
          }
        },
      const SingleActivator(LogicalKeyboardKey.enter): ?_confirmation,
    },
    child: Focus(autofocus: true, child: child),
  );

  @override
  Widget build(BuildContext context) {
    final title = _match.solo ? arenaNames[_view.stage] : '双人对决';
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            if (_match.solo)
              Center(
                child: Text(
                  '${_view.stage + 1} / 4',
                  style: const TextStyle(color: fog),
                ),
              ),
            IconButton(
              tooltip: '战斗规则',
              onPressed: () => showBattleRules(context),
              icon: const Icon(Icons.help_outline),
            ),
          ],
        ),
        body: _withShortcuts(
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 560;
                final fighting =
                    _view.phase == BattlePhase.fighting || _motion.value < 1;
                final docked = compact && fighting && !_match.handoff;
                final scroll = SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16, compact ? 4 : 24, 16, 16),
                  child: _match.handoff
                      ? Padding(
                          padding: const EdgeInsets.only(top: 60),
                          child: _handoff(),
                        )
                      : fighting
                      ? _field(compact)
                      : _result(),
                );
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1040),
                    child: docked
                        ? Column(
                            children: [
                              Expanded(child: scroll),
                              DecoratedBox(
                                decoration: const BoxDecoration(
                                  color: ink,
                                  border: Border(
                                    top: BorderSide(color: border),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    3,
                                    8,
                                    7,
                                  ),
                                  child: _actions(showEnergy: false),
                                ),
                              ),
                            ],
                          )
                        : scroll,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _handoff() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.visibility_off_outlined, size: 48, color: moss),
        const SizedBox(height: 20),
        Text(
          '轮到${_name(_view.turn)}',
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const Text('将设备交给下一位玩家。'),
        const SizedBox(height: 20),
        FilledButton(onPressed: _match.uncover, child: const Text('查看我的手牌')),
      ],
    ),
  );

  BattleCard? get _selectedCard {
    final slot = _selected;
    return slot != null && slot < _view.hand.length
        ? widget.cards[_view.hand[slot]]
        : null;
  }

  Widget _field(bool compact) {
    final left = _match.seat;
    final right = 1 - left;
    final turnLabel = _match.ownsTurn ? '你的回合' : '${_name(_view.turn)}的回合';
    final selected = _selectedCard;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _vitals(left, moss)),
            const SizedBox(width: 9),
            Expanded(child: _vitals(right, ember)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text('第 ${_view.round} 轮', style: const TextStyle(color: fog)),
            const Spacer(),
            if (compact && _match.ownsTurn) ...[
              _energy(),
              const SizedBox(width: 12),
            ],
            Text(
              turnLabel,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: _match.ownsTurn ? moss : ember,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        _track(left, compact),
        const SizedBox(height: 6),
        _trackStatus(left),
        const SizedBox(height: 5),
        DecoratedBox(
          decoration: BoxDecoration(
            color: slate,
            border: Border.all(
              color: _preview != null
                  ? foldGold.withValues(alpha: .45)
                  : border,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Text(
              _preview != null
                  ? _outcome(_preview!, left)
                  : selected != null && selected.cost > _view.energy
                  ? '能量不足 · ${selected.text}'
                  : selected?.text ?? _hint(),
              key: const ValueKey('battle-preview'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _preview == null ? fog : ivory,
                height: 1.25,
                fontSize: 13,
              ),
            ),
          ),
        ),
        if (_forecast.length == 4 && _match.ownsTurn) ...[
          const SizedBox(height: 5),
          _intent(),
        ],
        if (_match.disconnected)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('对方连接已断开。本局已停止。', textAlign: TextAlign.center),
          ),
        if (_error != null)
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: ember),
          ),
        if (_retry)
          TextButton(
            onPressed: () => _run(_match.stepRival),
            child: const Text('重试'),
          ),
        const SizedBox(height: 8),
        if (_view.hand.isNotEmpty) _hand(compact),
        if (!compact && _match.ownsTurn) ...[
          const SizedBox(height: 10),
          _actions(showEnergy: true),
        ],
      ],
    );
  }

  Widget _energy() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        Padding(
          padding: const EdgeInsets.only(right: 5),
          child: Transform.rotate(
            angle: .7854,
            child: Container(
              width: 7,
              height: 7,
              color: i < _view.energy ? moss : border,
            ),
          ),
        ),
      Text(
        '能量 ${_view.energy} / 3',
        style: const TextStyle(color: moss, fontWeight: FontWeight.w800),
      ),
    ],
  );

  Widget _actions({required bool showEnergy}) {
    final selected = _selectedCard;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 5,
      children: [
        if (showEnergy) _energy(),
        FilledButton(
          key: const ValueKey('play-selected'),
          onPressed: _confirmation,
          child: Text(
            _choosingFold
                ? '确认折点'
                : selected == null
                ? '出牌'
                : '打出${selected.name}',
          ),
        ),
        OutlinedButton(
          key: const ValueKey('choose-fold'),
          onPressed: _ready && _view.energy > 0
              ? () => setState(() {
                  final opening = !_choosingFold;
                  _clearSelection();
                  _choosingFold = opening;
                  _error = null;
                })
              : null,
          child: Text(_choosingFold ? '取消选点' : '设折点 · 1'),
        ),
        TextButton(
          key: const ValueKey('pass-turn'),
          onPressed: _ready
              ? () => _run(() => _match.issue(BattleCommand.pass))
              : null,
          child: const Text('结束回合'),
        ),
      ],
    );
  }

  Widget _trackStatus(int left) => AnimatedBuilder(
    animation: _motion,
    builder: (context, _) {
      final time = _motion.value;
      final fold = (time < foldChangeAt(_view) ? _before : _view).fold;
      final echo = visibleEcho(_before, _view, time);
      final rebounds = _view.tip != noPosition && _view.tip != _view.pressure;
      final crack = switch (time) {
        < castEnd => _location(_before.pressure, left),
        < impactAt when _view.tip != noPosition => '移动中',
        < recoilEnd when rebounds => '正在回弹',
        _ => _location(_view.pressure, left),
      };
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text('裂纹$crack', style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(
            fold == noPosition ? '场上没有折点' : '折点${_location(fold, left)}',
            style: TextStyle(color: fold == noPosition ? fog : foldGold),
          ),
          if (echo != noPosition)
            Text(
              '回响${_location(echo, left)}',
              style: const TextStyle(color: echoBlue),
            ),
        ],
      );
    },
  );

  Widget _track(int left, bool compact) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: SizedBox(
      height: compact ? 136 : 238,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final move = _move;
          final displayed = left == 0
              ? foldPositions.indexed
              : foldPositions.indexed.toList().reversed;
          return Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ArenaArt(stage: _view.stage),
                    CustomPaint(painter: TrackBed(stage: _view.stage)),
                  ],
                ),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  painter: FractureField(
                    motion: _motion,
                    before: _before,
                    after: _view,
                    preview: _preview,
                    reverse: left == 1,
                    tone: move?.actor == left ? moss : ember,
                  ),
                ),
              ),
              if (move != null && _motion.value < 1) ...[
                if (move.card case final id?)
                  _flight(id, move.actor == left, size, left),
                if (_view.strike > 0) _impactLabel(size, left),
                if (_view.echoStrike > 0) _impactLabel(size, left, echo: true),
              ],
              if (_choosingFold)
                for (final (slot, position) in displayed)
                  _foldTarget(size, left, position, slot),
            ],
          );
        },
      ),
    ),
  );

  Widget _foldTarget(Size size, int left, int position, int slot) {
    final point = trackPoint(size, position, left == 1);
    final width = (size.width * .107).clamp(24.0, 49.0);
    final burned = _view.scar == position;
    final available =
        _ready &&
        !burned &&
        _view.pressure != position &&
        _view.fold != position;
    return Positioned(
      left: point.dx - width / 2,
      top: point.dy - 24,
      width: width,
      height: 48,
      child: Semantics(
        button: true,
        selected: slot == _foldSlot,
        label: '${burned ? '焦痕' : '折点'}${_location(position, left)}',
        child: Material(
          color: slot == _foldSlot ? foldGold : const Color(0xe52a323a),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: available ? foldGold : border),
          ),
          child: InkWell(
            key: ValueKey('fold-slot-$slot'),
            borderRadius: BorderRadius.circular(10),
            onTap: available ? () => _select(BattleCommand.fold, slot) : null,
            child: Center(
              child: Text(
                burned ? '×' : '${left == 0 ? position : -position}',
                style: TextStyle(
                  color: slot == _foldSlot
                      ? ink
                      : available
                      ? foldGold
                      : fog,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _location(int position, int left) => position == 0
      ? '在中点'
      : '偏向${(position > 0 ? 1 : 0) == left ? '你' : _name(1 - left)} ${position.abs()} 格';

  String _hint() {
    if (_motion.value < 1) {
      final id = _move?.card;
      return id == null ? '设置折点' : widget.cards[id].name;
    }
    if (_choosingFold) return '点一个空刻度。折点会挡住它后面的回响。';
    if (_view.revision == 0 && _match.solo) return '点「断弦」，看它撞中金色折点。';
    if (_view.revision == 1 && _match.solo && _view.echo) {
      return '用「分光」穿过蓝色回响，追回 1 点能量。';
    }
    if (_view.round == 1 &&
        _match.solo &&
        _view.stage > 0 &&
        _move?.command != BattleCommand.play) {
      return arenaRules[_view.stage];
    }
    if (_move?.card case final int id when _view.fracture >= 0) {
      final target = _view.fracture;
      final damage = _before.hp[target] - _view.hp[target];
      final card = widget.cards[id].name;
      final note = damage > 0 ? '${_name(target)}失去 $damage 点生命' : '护盾挡住了伤害';
      final contacts = [
        if (_view.echoStrike > 0) '引爆回响',
        if (_view.strike > 0) _view.tip.abs() == 12 ? '撞壁' : '撞中折点',
      ];
      return '$card ${contacts.join('后')}，$note。';
    }
    if (!_match.ownsTurn) return '等待对手出牌';
    if (_view.echo) return '可以穿过回响接着撞击。对手也能抢走它。';
    return '选牌预览路线。也可以设折点，或把裂纹推到墙上。';
  }

  Widget _intent() {
    final action = switch (BattleCommand.values[_forecast[0]]) {
      BattleCommand.play => '先出${widget.cards[_forecast[2]].name}',
      BattleCommand.fold => '先设折点',
      _ => '跳过',
    };
    return Text(
      '结束回合后 · 对手$action · 预计损失 ${_forecast[3]} 生命',
      textAlign: TextAlign.center,
      style: TextStyle(color: _forecast[3] > 0 ? ember : fog, fontSize: 12),
    );
  }

  String _outcome(BattleView next, int left) {
    final result = <String>[];
    if (next.echoStrike > 0) result.add('引爆回响 ${next.echoStrike} 点');
    if (next.echoRefundUsed && !_view.echoRefundUsed) result.add('回收 1 能量');
    final hitsWall = next.tip.abs() == 12;
    if (hitsWall) {
      result.add('撞壁 ${next.strike} 点');
    } else if (next.strike > 0) {
      result.add('撞中折点 ${next.strike} 点');
    }
    if (next.tip == noPosition &&
        next.anchor[1 - left] < _view.anchor[1 - left]) {
      result.add('推进被锚定抵消');
    }
    if (next.tip != noPosition &&
        next.strike > 0 &&
        next.tip.abs() != 12 &&
        next.tip != next.pressure) {
      result.add('裂纹弹回');
    }
    if (next.fold != noPosition && next.fold != _view.fold) {
      result.add('折点${_location(next.fold, left)}');
    }
    for (final side in [1 - left, left]) {
      final hp = next.hp[side] - _view.hp[side];
      final shield = next.shield[side] - _view.shield[side];
      final anchor = next.anchor[side] - _view.anchor[side];
      final parts = [
        if (hp != 0) '生命${_signed(hp)}',
        if (shield != 0) '护盾${_signed(shield)}',
        if (anchor != 0) '锚定${_signed(anchor)}',
      ];
      if (parts.isNotEmpty) {
        result.add('${side == left ? '你' : '对手'}${parts.join('、')}');
      }
    }
    if (hitsWall) {
      result.add('弹回后裂纹${_location(next.pressure, left)}');
    } else if (next.pressure != _view.pressure) {
      result.add('裂纹${_location(next.pressure, left)}');
    }
    return result.isEmpty ? '场上状态无变化' : result.join(' · ');
  }

  String _signed(int value) => value > 0 ? '+$value' : '−${-value}';

  Widget _vitals(int seat, Color tone) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _motion,
      builder: (context, _) {
        final time = _motion.value;
        final hit = _view.fracture == seat;
        final impact = hit
            ? (_view.strike > 0 ? impactAt : echoAt(_before, _view))
            : castEnd;
        final showed = time >= impact;
        final hp = (showed ? _view : _before).hp[seat];
        final shield = (showed ? _view : _before).shield[seat];
        final anchor = (time >= castEnd ? _view : _before).anchor[seat];
        final delta = _view.hp[seat] - _before.hp[seat];
        final settle = phase(time, impact, .95, Curves.easeOutCubic);
        final bar = _before.hp[seat] + delta * settle;
        final flash = hit && showed ? 1 - phase(time, impact, .92) : 0.0;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: slate,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Color.lerp(border, foldGold, flash)!),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name(seat),
                  style: TextStyle(color: tone, fontWeight: FontWeight.w700),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$hp / ${_view.maxHp[seat]}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (delta != 0 && showed && time < 1)
                      Text(
                        _signed(delta),
                        style: TextStyle(
                          color: delta < 0 ? ember : moss,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                  ],
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: bar / _view.maxHp[seat],
                    minHeight: 4,
                    color: tone,
                    backgroundColor: border,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '盾 $shield   锚 $anchor',
                  maxLines: 1,
                  style: const TextStyle(color: fog, fontSize: 12),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _flight(int id, bool ownSide, Size size, int left) {
    const width = 82.0;
    const height = 31.0;
    final crack = trackPoint(size, _before.pressure, left == 1);
    final x = (crack.dx - width / 2).clamp(5.0, size.width - width - 5);
    final source = Offset(
      ownSide ? size.width * .24 : size.width * .69,
      ownSide ? size.height - height : 4,
    );
    final dock = Offset(x, (crack.dy - 70).clamp(4.0, size.height));
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _motion,
          child: RepaintBoundary(
            child: Material(
              color: ink,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
                side: BorderSide(color: ownSide ? moss : ember),
              ),
              child: Row(
                children: [
                  SizedBox(width: height, height: height, child: BattleArt(id)),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      widget.cards[id].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
          builder: (context, child) {
            final time = _motion.value;
            if (time >= .43) return const SizedBox.shrink();
            final arrive = phase(time, 0, castEnd, Curves.easeOutCubic);
            final position = Offset.lerp(source, dock, arrive)!;
            return Align(
              alignment: Alignment.topLeft,
              child: Transform.translate(
                offset: position,
                child: Opacity(
                  opacity: 1 - phase(time, .27, .43),
                  child: SizedBox(width: width, height: height, child: child),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _impactLabel(Size size, int left, {bool echo = false}) {
    final point = trackPoint(size, echo ? _view.echoTip : _view.tip, left == 1);
    const width = 99.0;
    final text = echo
        ? '回响 ${_view.echoStrike}'
        : '${_view.tip.abs() == 12 ? '撞壁' : '折点'} ${_view.strike}';
    return Positioned(
      width: width,
      top: echo && _view.strike > 0 ? size.height - 32 : 9,
      left: (point.dx - width / 2).clamp(0.0, size.width - width),
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _motion,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: echo ? echoBlue : foldGold,
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
          builder: (context, child) {
            final time = _motion.value;
            final impact = echo ? echoAt(_before, _view) : impactAt;
            if (time < impact || time == 1) return const SizedBox.shrink();
            return Transform.translate(
              offset: Offset(0, -8 * phase(time, impact, 1)),
              child: Opacity(opacity: 1 - phase(time, .85, 1), child: child),
            );
          },
        ),
      ),
    );
  }

  Widget _hand(bool compact) => SizedBox(
    height: compact ? 88 : 174,
    child: LayoutBuilder(
      builder: (context, box) {
        final width = ((box.maxWidth - 24) / 5).clamp(48.0, 165.0);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (slot, id) in _view.hand.indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: SizedBox(
                    width: width,
                    child: ImageCard(
                      key: ValueKey('battle-hand-$slot'),
                      id: id,
                      card: widget.cards[id],
                      selected: _selected == slot,
                      compact: compact,
                      available: widget.cards[id].cost <= _view.energy,
                      onTap: _ready
                          ? () => _select(BattleCommand.play, slot)
                          : null,
                      onDetail: () => cardDetail(
                        context,
                        widget.cards[id],
                        id,
                        widget.loadAtlas,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );

  Widget _result() {
    if (_view.phase == BattlePhase.ended) {
      final title = _view.winner == 2
          ? '平局'
          : _match.solo
          ? (_view.winner == 0 ? '远征完成' : '远征结束')
          : '${_name(_view.winner)}获胜';
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.flag_outlined, size: 54, color: moss),
            const SizedBox(height: 15),
            Text(title, style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 13),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('返回大厅'),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '击败${_view.rival}',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 5),
        const Text('换一张牌并回复 12 生命，或休整回复 24 生命。'),
        const SizedBox(height: 13),
        SizedBox(
          height: 150,
          child: Row(
            children: [
              for (final (index, id) in _view.rewards.indexed)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ImageCard(
                      card: widget.cards[id],
                      id: id,
                      selected: _reward == index,
                      onTap: () => setState(() => _reward = index),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_reward case final reward?) ...[
          const SizedBox(height: 12),
          const Text('选一张从牌组移除的牌'),
          Wrap(
            spacing: 7,
            children: [
              for (final (slot, id) in _view.deck.indexed)
                ActionChip(
                  label: Text(widget.cards[id].name),
                  onPressed: _ready
                      ? () => _run(
                          () => _match.issue(
                            BattleCommand.swap,
                            reward * 10 + slot,
                          ),
                        )
                      : null,
                ),
            ],
          ),
        ],
        if (_error != null) Text(_error!, style: const TextStyle(color: ember)),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _ready
              ? () => _run(() => _match.issue(BattleCommand.rest))
              : null,
          child: const Text('休整，进入下一战'),
        ),
      ],
    );
  }
}
