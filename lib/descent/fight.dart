import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../src/rust/api/descent.dart';
import 'audio.dart';
import 'board.dart';
import 'campaign.dart';
import 'style.dart';

const combatMotion = Duration(milliseconds: 470);

class DescentFight extends StatefulWidget {
  const DescentFight({
    super.key,
    required this.campaign,
    required this.cards,
    required this.audio,
  });
  final Campaign campaign;
  final List<DescentCard> cards;
  final DescentAudio audio;

  @override
  State<DescentFight> createState() => _DescentFightState();
}

class _DescentFightState extends State<DescentFight>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: combatMotion,
    value: 1,
  );
  final _log = <String>[];
  final _handScroll = ScrollController();
  late DescentView _last = widget.campaign.view;
  DescentView? _previous;
  int? _slot, _hover, _armed;
  bool _enemyPlan = false;
  bool _echoPlan = false;
  bool _overloadPlan = false;
  bool _enemyHover = false;
  List<int> _targets = const [];

  Campaign get _campaign => widget.campaign;
  DescentView get _view => _campaign.view;
  int? get _card =>
      _slot != null && _slot! < _view.hand.length ? _view.hand[_slot!] : null;
  DescentCard? get _spec => _card == null ? null : widget.cards[_card! & 127];
  int? get _target =>
      _armed ?? _hover ?? (_targets.contains(noCell) ? noCell : null);
  bool get _showEnemyPlan =>
      _enemyPlan || (_enemyHover && !_echoPlan && !_overloadPlan);
  int? _healthLoss(DescentView? end) =>
      end == null ? null : math.max(0, _view.hp - end.hp);

  @override
  void initState() {
    super.initState();
    _log.addAll(_last.events);
    _campaign.addListener(_changed);
  }

  @override
  void dispose() {
    _campaign.removeListener(_changed);
    _motion.dispose();
    _handScroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (_view.revision == _last.revision) return;
    final heldOnly =
        _view.hold != _last.hold &&
        _view.events.isEmpty &&
        _view.round == _last.round;
    setState(() {
      _previous = _last;
      _last = _view;
      _log.addAll(_view.events);
      if (!heldOnly) _clear();
    });
    if (!heldOnly) {
      final prior = _previous!;
      final opened = prior.gateA != _view.gateA || prior.gateB != _view.gateB;
      final warped = _view.steps.any((step) => step.warp);
      final burst = _view.events.any((event) => event.startsWith('裂门过载 · 双门'));
      final sound = switch (_view.phase) {
        _ when burst => ShaftSound.overload,
        _ when prior.echoUses != _view.echoUses => ShaftSound.echo,
        DescentPhase.won || DescentPhase.draft => ShaftSound.reward,
        _ when warped => ShaftSound.warp,
        _ when opened => ShaftSound.gate,
        _
            when _view.hp < prior.hp ||
                _view.enemies.length < prior.enemies.length ||
                _view.enemies.any(
                  (foe) => prior.enemies.any(
                    (old) => old.id == foe.id && old.hp > foe.hp,
                  ),
                ) =>
          ShaftSound.impact,
        _ => ShaftSound.turn,
      };
      widget.audio.play(sound);
      if (sound != ShaftSound.reward &&
          (_view.phase == DescentPhase.won ||
              _view.phase == DescentPhase.draft)) {
        widget.audio.play(ShaftSound.reward);
      }
      final visibleMotion =
          opened ||
          _view.hp < prior.hp ||
          (_view.round != prior.round && prior.vents.isNotEmpty) ||
          _view.steps.isNotEmpty ||
          _view.enemies.length != prior.enemies.length ||
          prior.enemies.any(
            (old) => !_view.enemies.any(
              (foe) =>
                  foe.id == old.id &&
                  foe.hp >= old.hp &&
                  foe.guard >= old.guard,
            ),
          );
      if (visibleMotion && !MediaQuery.disableAnimationsOf(context)) {
        _motion.forward(from: 0);
      } else {
        _motion.value = 1;
      }
    }
  }

  void _clear() {
    _slot = null;
    _armed = null;
    _hover = null;
    _targets = const [];
    _enemyPlan = false;
    _echoPlan = false;
    _overloadPlan = false;
    _enemyHover = false;
  }

  void _select(int index) {
    if (index >= _view.hand.length || _view.phase != DescentPhase.fight) return;
    setState(() {
      final same = _slot == index;
      _clear();
      if (!same) {
        _slot = index;
        _targets = _campaign.targets(index);
      }
    });
    if (_slot != null &&
        _handScroll.hasClients &&
        _handScroll.position.maxScrollExtent > 0) {
      final context = _cardKeys[index].currentContext;
      if (context != null) {
        unawaited(
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 150),
          ),
        );
      }
    }
  }

  final _cardKeys = List.generate(8, (_) => GlobalKey());

  void _play(int cell) {
    final slot = _slot;
    if (slot != null &&
        _targets.contains(cell) &&
        _campaign.apply(DescentCommand.play, slot, cell)) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  void _onCell(int cell, PointerDeviceKind kind) {
    final tapToPreview =
        kind == PointerDeviceKind.touch ||
        kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus;
    if (tapToPreview && _armed != cell) {
      setState(() => _armed = cell);
    } else {
      _play(cell);
    }
  }

  void _hold([int? index]) {
    final slot = index ?? _slot;
    if (slot != null) _campaign.apply(DescentCommand.hold, slot);
  }

  void _cycleTarget(int direction) {
    if (_targets.isEmpty || _targets.contains(noCell)) return;
    final cells = _targets.toList()..sort();
    final current = cells.indexOf(_target ?? noCell);
    final index = current == -1 && direction < 0
        ? cells.length - 1
        : (current + direction) % cells.length;
    setState(() => _armed = cells[index]);
  }

  void _pass() => _campaign.apply(DescentCommand.pass);

  void _toggleEnemyPlan() {
    final show = !_enemyPlan;
    setState(() {
      _clear();
      _enemyPlan = show;
    });
  }

  void _planEcho() {
    if (_echoPlan) {
      if (_campaign.apply(DescentCommand.echo)) {
        unawaited(HapticFeedback.mediumImpact());
      }
    } else if (_view.echoEnemy != noCell && _view.energy > 0) {
      setState(() {
        _clear();
        _echoPlan = true;
      });
    }
  }

  void _planOverload() {
    if (_overloadPlan) {
      if (_campaign.apply(DescentCommand.overload)) {
        unawaited(HapticFeedback.heavyImpact());
      }
    } else if (_campaign.forecast(DescentCommand.overload) != null) {
      setState(() {
        _clear();
        _overloadPlan = true;
      });
    }
  }

  void _inspect(DescentEnemy enemy) {
    final (label, icon, color) = enemyIntent(enemy, _view.enemies.length - 1);
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(enemy.name),
          content: SizedBox(
            width: 270,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(foeArt(enemy.kind), height: 150),
                const SizedBox(height: 12),
                Text(
                  '生命 ${enemy.hp}/${enemy.maxHp}　护甲 ${enemy.guard}',
                  style: mono(13),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: color),
                    const SizedBox(width: 9),
                    Text(label),
                  ],
                ),
                if (enemy.intent == DescentIntent.attack)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      enemy.reach == 0
                          ? '只能攻击入口前的第一排。'
                          : '可从靠近入口的前 ${enemy.reach + 1} 排攻击。',
                    ),
                  ),
                if (enemy.kind == 5)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('打断使督工的意图强度减少 4。'),
                  ),
              ],
            ),
          ),
          actions: [ShaftButton('关闭', onPressed: () => Navigator.pop(context))],
        ),
      ),
    );
  }

  void _showLog(DescentView? enemyPhase) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('战斗记录'),
          content: SizedBox(
            width: 390,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (enemyPhase != null) ...[
                    Text('结束回合预演', style: display(17, color: jade)),
                    const SizedBox(height: 6),
                    if (enemyPhase.events.isEmpty) const Text('敌人行动后无伤害。'),
                    for (final event in enemyPhase.events) Text(event),
                    const Divider(height: 22),
                  ],
                  for (final line in _log.reversed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(line, style: const TextStyle(color: nickel)),
                    ),
                  if (_log.isEmpty) const Text('还没有结算记录。'),
                ],
              ),
            ),
          ),
          actions: [ShaftButton('关闭', onPressed: () => Navigator.pop(context))],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enemyPhase = _campaign.forecast(DescentCommand.pass);
    final target = _target;
    final echo = _echoPlan ? _campaign.forecast(DescentCommand.echo) : null;
    final overload = _overloadPlan
        ? _campaign.forecast(DescentCommand.overload)
        : null;
    final shot = _slot == null || target == null
        ? null
        : _campaign.forecast(DescentCommand.play, _slot!, target);
    final planned = overload ?? echo ?? shot;
    final response = switch (planned?.phase) {
      DescentPhase.fight when overload != null => _campaign.response(
        DescentCommand.overload,
      ),
      DescentPhase.fight when echo != null => _campaign.response(
        DescentCommand.echo,
      ),
      DescentPhase.fight => _campaign.response(
        DescentCommand.play,
        _slot!,
        target!,
      ),
      _ => null,
    };
    final loss = _healthLoss(enemyPhase) ?? 0;
    final board = CombatBoard(
      view: _view,
      forecast: _showEnemyPlan ? enemyPhase : planned,
      echoPreview: echo != null,
      overloadPreview: overload != null,
      previous: _previous,
      motion: _motion,
      legal: _targets,
      hot: target,
      onAim: (cell) {
        if (mounted && _hover != cell) setState(() => _hover = cell);
      },
      onTap: _onCell,
      onInspect: _inspect,
    );
    return CallbackShortcuts(
      bindings: {
        for (final (index, key) in const [
          LogicalKeyboardKey.digit1,
          LogicalKeyboardKey.digit2,
          LogicalKeyboardKey.digit3,
          LogicalKeyboardKey.digit4,
          LogicalKeyboardKey.digit5,
          LogicalKeyboardKey.digit6,
          LogicalKeyboardKey.digit7,
          LogicalKeyboardKey.digit8,
        ].indexed)
          SingleActivator(key, includeRepeats: false): () => _select(index),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            setState(_clear),
        const SingleActivator(LogicalKeyboardKey.keyR, includeRepeats: false):
            _hold,
        const SingleActivator(LogicalKeyboardKey.keyE, includeRepeats: false):
            _planEcho,
        const SingleActivator(LogicalKeyboardKey.keyQ, includeRepeats: false):
            _planOverload,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _cycleTarget(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _cycleTarget(1),
        const SingleActivator(LogicalKeyboardKey.space, includeRepeats: false):
            _pass,
        const SingleActivator(
          LogicalKeyboardKey.enter,
          includeRepeats: false,
        ): () {
          if (_overloadPlan) {
            _planOverload();
          } else if (_echoPlan) {
            _planEcho();
          } else if (_target case final cell?) {
            _play(cell);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 885;
            final reserve = wide ? 245.0 : 261.0;
            final fieldHeight = (box.maxHeight - reserve - 47).clamp(
              236.0,
              640.0,
            );
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: SizedBox(
                          height: fieldHeight + reserve,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _title(wide),
                              SizedBox(
                                height: fieldHeight,
                                child: wide
                                    ? Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(child: board),
                                          const SizedBox(width: 13),
                                          RepaintBoundary(
                                            child: SizedBox(
                                              width: 258,
                                              child: _briefing(
                                                planned,
                                                enemyPhase,
                                                response,
                                                side: true,
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : board,
                              ),
                              if (!wide)
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: SizedBox(
                                    height: 80,
                                    child: _briefing(
                                      planned,
                                      enemyPhase,
                                      response,
                                    ),
                                  ),
                                ),
                              _tactics(wide, loss),
                              const SizedBox(height: 6),
                              Expanded(
                                child: RepaintBoundary(
                                  child: _hand(wide: wide),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 2),
                    _controls(loss, enemyPhase, wide),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _title(bool wide) => SizedBox(
    height: wide ? 48 : 37,
    child: Row(
      children: [
        Expanded(
          child: Text(
            _view.wave,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: display(wide ? 28 : 20),
          ),
        ),
        if (_view.round >= 7)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              '矿压 ${_view.round - 5}',
              style: mono(11, color: danger),
            ),
          ),
        if (_view.endless && _view.vents.isNotEmpty && wide)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Tooltip(
              message: terrainInfo(_view.terrain).$3,
              child: Text(
                terrainInfo(_view.terrain).$1,
                style: mono(12, color: terrainInfo(_view.terrain).$2),
              ),
            ),
          ),
        Text('第 ${_view.round} 回合', style: mono(12, color: copper)),
      ],
    ),
  );

  Widget _tactics(bool wide, int loss) {
    final (name, icon, tint, text) = echoInfo(_view.echo);
    final captured = _view.echoEnemy != noCell;
    final ready =
        captured && _view.energy > 0 && _view.phase == DescentPhase.fight;
    final status = _view.echoSpent
        ? '本回合已关闭'
        : captured
        ? '${_view.enemies.firstWhere((enemy) => enemy.id == _view.echoEnemy).name} · ${_view.energy == 0 ? '能量不足' : '已充能'}'
        : '推拉敌人穿门以充能';
    final foldback = Tooltip(
      message: '折返 · $name (E)\n$text',
      child: OutlinedButton(
        key: const ValueKey('descent-echo'),
        onPressed: ready ? _planEcho : null,
        style: OutlinedButton.styleFrom(
          foregroundColor: _echoPlan ? soot : tint,
          backgroundColor: _echoPlan ? tint : tint.withValues(alpha: .09),
          disabledForegroundColor: nickel,
          disabledBackgroundColor: iron,
          side: BorderSide(color: ready ? tint : edge),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Row(
          mainAxisAlignment: wide
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _echoPlan
                    ? '确认折返 · 1 能量'
                    : ready
                    ? '折返 · $name · 1 能量'
                    : '折返 · $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
    final canBurst =
        _view.endless &&
        _view.charge == 2 &&
        _campaign.forecast(DescentCommand.overload) != null;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: SizedBox(
        height: 42,
        child: Row(
          children: [
            if (wide) ...[
              SizedBox(width: 216, child: foldback),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  status,
                  style: mono(12, color: ready ? tint : nickel),
                ),
              ),
            ] else
              Expanded(child: foldback),
            if (_view.endless) ...[
              const SizedBox(width: 6),
              Tooltip(
                message:
                    '${canBurst
                        ? overloadHelp
                        : _view.charge < 2
                        ? overloadHelp
                        : '双门已蓄满。需要两端连通且有敌人在爆炸范围内。'} (Q)',
                child: OutlinedButton(
                  key: const ValueKey('descent-overload'),
                  onPressed: canBurst ? _planOverload : null,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 6),
                    foregroundColor: _overloadPlan ? soot : flare,
                    backgroundColor: _overloadPlan
                        ? flare
                        : flare.withValues(alpha: .09),
                    side: BorderSide(color: canBurst ? flare : edge),
                  ),
                  child: Text(_overloadPlan ? '引爆' : '过载 ${_view.charge}/2'),
                ),
              ),
            ],
            const SizedBox(width: 6),
            Tooltip(
              message: '预演敌方行动',
              child: ShaftButton(
                loss == 0 ? '预演敌方' : '预演 · −$loss',
                key: const ValueKey('descent-enemy-preview'),
                icon: wide ? Icons.visibility_outlined : null,
                primary: _enemyPlan,
                onPressed: _view.phase == DescentPhase.fight
                    ? _toggleEnemyPlan
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hand({required bool wide}) => LayoutBuilder(
    builder: (context, box) {
      const gap = 7.0;
      final count = _view.hand.length;
      final visible = math.min(count, 5);
      final desired =
          (box.maxWidth - gap * math.max(visible - 1, 0)) /
          math.max(1, visible);
      final width = desired.clamp(wide ? 112.0 : 54.0, 154.0);
      final content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, id) in _view.hand.indexed) ...[
            if (index != 0) const SizedBox(width: gap),
            SizedBox(
              key: _cardKeys[index],
              width: width,
              height: box.maxHeight - 9,
              child: CardFace(
                key: ValueKey('descent-hand-$index'),
                id: id,
                card: widget.cards[id & 127],
                selected: index == _slot,
                held: index == _view.hold,
                available: widget.cards[id & 127].cost <= _view.energy,
                onTap: () => _select(index),
                onLongPress: () => _hold(index),
              ),
            ),
          ],
        ],
      );
      return DecoratedBox(
        decoration: shaftPanel(),
        child: Align(
          alignment: Alignment.topCenter,
          child: count == 0
              ? Center(child: Text('手牌已用完', style: mono(12)))
              : SingleChildScrollView(
                  controller: _handScroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(top: 7, bottom: 2),
                  child: content,
                ),
        ),
      );
    },
  );

  Widget _controls(int loss, DescentView? enemyPhase, bool wide) {
    final self = _targets.contains(noCell);
    return SizedBox(
      height: 45,
      child: Row(
        children: [
          Tooltip(
            message: '本轮可用能量',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.bolt, size: 21, color: jade),
                Text('${_view.energy}', style: mono(19, color: jade)),
                if (wide)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text('能量', style: mono(12)),
                  ),
              ],
            ),
          ),
          if (wide) ...[
            const SizedBox(width: 18),
            Text('抽 ${_view.draw}  /  弃 ${_view.discard}', style: mono(12)),
          ],
          const Spacer(),
          if (_slot != null) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: _view.hold == _slot ? '取消保留 (R)' : '保留到下回合 (R)',
              onPressed: _hold,
              icon: Icon(
                _view.hold == _slot ? Icons.bookmark : Icons.bookmark_outline,
                color: jade,
                size: 19,
              ),
            ),
            if (self || _armed != null)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ShaftButton(
                  '打出',
                  key: const ValueKey('descent-play-self'),
                  onPressed: () => _play(_armed ?? noCell),
                ),
              ),
          ],
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: '战斗记录',
            onPressed: () => _showLog(enemyPhase),
            icon: const Icon(Icons.receipt_long_outlined, size: 18),
          ),
          const SizedBox(width: 3),
          MouseRegion(
            onEnter: (_) => setState(() => _enemyHover = true),
            onExit: (_) {
              if (mounted) setState(() => _enemyHover = false);
            },
            child: ShaftButton(
              loss > 0 ? '结束 · −$loss' : '结束回合',
              key: const ValueKey('descent-pass'),
              icon: wide ? Icons.fast_forward_rounded : null,
              primary: true,
              onPressed: _view.phase == DescentPhase.fight ? _pass : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _briefing(
    DescentView? shot,
    DescentView? enemyPhase,
    DescentView? response, {
    bool side = false,
  }) {
    final spec = _spec;
    final preview = _showEnemyPlan ? enemyPhase : shot;
    final currentLoss = _healthLoss(enemyPhase);
    final plannedLoss = _healthLoss(response);
    final attackRisk = switch (shot?.phase) {
      _ when _showEnemyPlan || shot == null => null,
      DescentPhase.lost => '此操作将使远征失败',
      DescentPhase.fight when currentLoss != null && plannedLoss != null =>
        '本轮生命损失 · $currentLoss → $plannedLoss',
      DescentPhase.fight => null,
      _ => '此操作可结束战斗',
    };
    final riskColor = currentLoss == null || plannedLoss == null
        ? copper
        : plannedLoss < currentLoss
        ? jade
        : plannedLoss > currentLoss
        ? danger
        : nickel;
    final heading = _overloadPlan
        ? '裂门过载预演'
        : _echoPlan
        ? '折返预演 · ${echoInfo(_view.echo).$1}'
        : _showEnemyPlan
        ? '敌方行动预演'
        : spec != null
        ? '${spec.name}${_card! >= 128 ? '+' : ''}'
        : '战况';
    final text = _overloadPlan
        ? '两端及相邻格受到 6 伤害，随后双门关闭。'
        : _echoPlan
        ? (_view.enemies.any(
                (enemy) =>
                    enemy.cell == _view.echoCell && enemy.id != _view.echoEnemy,
              )
              ? switch (_view.echo) {
                  DescentEcho.sweep => '落点被占据。双方各受 4 伤害。',
                  DescentEcho.break_ => '落点被占据。清除双方护甲，各受 4 伤害。',
                  DescentEcho.ward => '落点被占据。双方各受 4 伤害，你获得 5 护甲。',
                }
              : echoInfo(_view.echo).$4)
        : _showEnemyPlan
        ? (currentLoss == null
              ? '当前无法预演敌方行动。'
              : currentLoss == 0
              ? '你本轮不会失去生命。'
              : '预计失去 $currentLoss 生命。')
        : spec != null
        ? (_card! >= 128 ? spec.tempered : spec.text)
        : _hint();
    final events =
        preview?.events ?? (spec == null ? _view.events : const <String>[]);
    final lines = side ? events : events.reversed.take(1).toList();
    return DecoratedBox(
      decoration: shaftPanel(
        tint: _overloadPlan
            ? flare
            : _echoPlan
            ? lilac
            : _showEnemyPlan
            ? copper
            : edge,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          vertical: side ? 17 : 6,
          horizontal: side ? 16 : 9,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (side ||
                spec != null ||
                _showEnemyPlan ||
                _echoPlan ||
                _overloadPlan)
              Text(heading, style: display(side ? 20 : 14)),
            if (attackRisk != null)
              Text(attackRisk, style: mono(side ? 12 : 11, color: riskColor)),
            if (side) const SizedBox(height: 7),
            Text(
              text,
              style: TextStyle(
                color: nickel,
                fontSize: side ? 13 : 11,
                height: 1.34,
              ),
            ),
            if (spec != null && _targets.isEmpty)
              const Text(
                '当前没有可用目标或能量不足。',
                style: TextStyle(color: danger, fontSize: 12),
              ),
            if (lines.isNotEmpty) ...[
              if (side) const Divider(height: 23),
              for (final event in lines)
                Padding(
                  padding: EdgeInsets.only(bottom: side ? 5 : 0),
                  child: Text(
                    event,
                    style: TextStyle(
                      color: preview == null ? copper : jade,
                      fontSize: side ? 12 : 11,
                    ),
                  ),
                ),
            ],
            if (side) ...[
              const Divider(height: 26),
              Text('敌方阵型', style: display(15)),
              const SizedBox(height: 9),
              for (final enemy in [
                ..._view.enemies,
              ]..sort((a, b) => a.cell.compareTo(b.cell)))
                _enemyRow(enemy),
            ],
          ],
        ),
      ),
    );
  }

  String _hint() {
    if (_view.echoEnemy != noCell && _view.energy > 0) {
      return '折返已充能。预演返回落点与伤害，再决定是否动用。';
    }
    if (_view.vents.isNotEmpty) {
      if (_view.endless) return terrainInfo(_view.terrain).$3;
      return '炉口会在敌人行动后喷发。让敌人停在橙色格上，可造成 4 伤害。';
    }
    if (_view.sector <= 1 &&
        _view.row == 0 &&
        _view.round == 1 &&
        _view.gateB == noCell) {
      return _view.gateA == noCell
          ? '选「刻门」，在猎犬靠入口一侧的空格放第一端。'
          : '再刻一端。之后用「牵索」把猎犬拉进门，或等它自己走进去。';
    }
    if (_view.sector <= 1 &&
        _view.row == 0 &&
        _view.round == 1 &&
        !_view.refund) {
      return '用「牵索」或「震针」把敌人推拉进裂门。主动触发可返还 1 能量。';
    }
    return _view.gateB == noCell
        ? '两端连通后，敌人踏入任一端都会被传送。'
        : _view.refund
        ? '本轮的裂门回能已经使用。'
        : '本轮首次主动触发裂门会返还 1 能量。';
  }

  Widget _enemyRow(DescentEnemy enemy) {
    final (label, icon, color) = enemyIntent(enemy, _view.enemies.length - 1);
    return InkWell(
      onTap: () => _inspect(enemy),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 31,
              height: 31,
              child: Image.asset(foeArt(enemy.kind)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    enemy.name,
                    style: const TextStyle(color: chalk, fontSize: 12),
                  ),
                  Row(
                    children: [
                      Icon(icon, size: 12, color: color),
                      const SizedBox(width: 4),
                      Text(label, style: mono(10, color: color)),
                    ],
                  ),
                ],
              ),
            ),
            Text('${enemy.hp}/${enemy.maxHp}', style: mono(11)),
          ],
        ),
      ),
    );
  }
}
