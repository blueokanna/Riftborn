import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../render/fold_atlas.dart';
import '../src/rust/api/duel.dart';
import 'journal.dart';
import 'prints.dart';
import 'studio.dart';

class DuelTable extends StatefulWidget {
  const DuelTable({
    super.key,
    required this.session,
    required this.cards,
    required this.foil,
  });
  final DuelSession session;
  final List<CardPrint> cards;
  final FoldAtlas? foil;
  @override
  State<DuelTable> createState() => _DuelTableState();
}

class _DuelTableState extends State<DuelTable>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const empty = -1;
  final _plan = List.filled(5, empty);
  int _selected = empty, _reward = empty;
  bool _cover = false, _reduced = false, _paused = false, _revealed = false;
  int _lastBeat = -1;
  late DuelView _view = widget.session.engine.view();
  List<BeatResult> _beats = [], _preview = [];
  List<int>? _before;
  late final _motion = AnimationController(vsync: this)
    ..addListener(_motionChanged);
  late final _revealOpacity = _motion.drive(
    CurveTween(curve: const Interval(0, .09, curve: Curves.easeOutCubic)),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cover = !_view.solo && _view.phase == DuelPhase.planning;
    if (_view.phase == DuelPhase.reveal) {
      _beats = widget.session.engine.beats();
      _motion.value = 1;
    }
    _refreshPreview();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced && _motion.isAnimating) _motion.value = 1;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden &&
        !_view.solo &&
        _view.phase == DuelPhase.planning &&
        !_cover) {
      setState(() => _cover = true);
    }
    if (state != AppLifecycleState.resumed && _motion.isAnimating) {
      _paused = true;
      _motion.stop();
    } else if (state == AppLifecycleState.resumed && _paused) {
      _paused = false;
      if (_motion.value < 1 && !_reduced) _motion.forward();
    }
  }

  void _motionChanged() {
    if (_beats.isEmpty) return;
    final p = _motion.value;
    final beat = math.min(
      _beats.length - 1,
      (p * (_beats.length + .4) - .4).floor(),
    );
    if (beat == _lastBeat && _revealed == (p == 1)) return;
    setState(() {
      _lastBeat = beat;
      _revealed = p == 1;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    super.dispose();
  }

  List<CardPrint> get cards => widget.cards;
  int get _cost => _plan
      .where((i) => i >= 0)
      .fold(0, (sum, i) => sum + cards[_view.hand[i]].cost);
  String _name(int seat) => seat == 0 ? '青弦' : _view.rival;
  List<int> get _placed => [for (final i in _plan) i < 0 ? i : _view.hand[i]];

  void _refreshPreview() =>
      _preview = _view.solo && _view.phase == DuelPhase.planning
      ? widget.session.engine.previewDuel(plan: _plan)
      : [];

  void _arrange(int slot, int hand) {
    if (hand == empty) {
      setState(() {
        _plan[slot] = empty;
        _refreshPreview();
      });
      return;
    }
    final current = _plan.indexOf(hand);
    final replaced = _plan[slot];
    final budget =
        _cost +
        (current >= 0 ? 0 : cards[_view.hand[hand]].cost) -
        (replaced < 0 ? 0 : cards[_view.hand[replaced]].cost);
    if (budget > _view.energy) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('能量不足。可移除一张已排好的牌。')));
      return;
    }
    setState(() {
      if (current >= 0) _plan[current] = empty;
      _plan[slot] = hand;
      _selected = empty;
      _refreshPreview();
    });
  }

  void _record(List<int> action) {
    final before = _view.hp;
    if (!widget.session.record(action)) return;
    HapticFeedback.selectionClick();
    setState(() {
      _view = widget.session.engine.view();
      _plan.fillRange(0, 5, empty);
      _selected = empty;
      _reward = empty;
      _cover = !_view.solo && _view.phase == DuelPhase.planning;
      _refreshPreview();
      _before = before;
      _beats = _view.phase == DuelPhase.reveal
          ? widget.session.engine.beats()
          : [];
    });
    if (_beats.isNotEmpty) {
      _motion.duration = Duration(milliseconds: 260 + _beats.length * 640);
      if (_reduced) {
        _motion.value = 1;
      } else {
        _motion.forward(from: 0);
      }
    }
  }

  void _submit() => _record([0, _view.seat, ..._plan]);

  void _confirmShortcut() {
    if (_cover) {
      setState(() => _cover = false);
    } else if (_view.phase == DuelPhase.reveal) {
      if (_motion.value < 1) {
        _motion.value = 1;
      } else {
        _record([1]);
      }
    } else if (_view.phase == DuelPhase.planning) {
      _submit();
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.enter): _confirmShortcut,
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_view.solo ? '远征 · ${_view.stage + 1}/4' : '本地对决'),
          actions: [
            IconButton(
              tooltip: '留隙规则',
              onPressed: () => showRules(context),
              icon: const Icon(Icons.help_outline_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              ValueListenableBuilder(
                valueListenable: widget.session.journal.saveFailed,
                builder: (context, failed, _) => failed
                    ? MaterialBanner(
                        content: const Text('自动存档失败。重试后可继续上局。'),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                widget.session.journal.save(widget.session),
                            child: const Text('重试存档'),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              Expanded(
                child: _cover
                    ? _privacy()
                    : switch (_view.phase) {
                        DuelPhase.planning => _scroll(_planning()),
                        DuelPhase.reveal => _scroll(_reveal()),
                        DuelPhase.reward => _scroll(_workshop()),
                        DuelPhase.ended => _scroll(_final()),
                      },
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _scroll(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1020),
      child: SingleChildScrollView(
        key: ValueKey(_view.phase),
        padding: const EdgeInsets.fromLTRB(15, 10, 15, 26),
        child: child,
      ),
    ),
  );

  Widget _privacy() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image(image: riftbornMark, width: 72, height: 72),
          const SizedBox(height: 14),
          Text(
            '请交给${_name(_view.seat)}',
            key: const ValueKey('handoff'),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          const Text('查看手牌之前，请让对手移开视线。', style: TextStyle(color: dim)),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => setState(() => _cover = false),
            child: const Text('查看我的手牌'),
          ),
        ],
      ),
    ),
  );

  Widget _health(List<int> hp, [List<int> guard = const [0, 0]]) => Row(
    children: [
      for (var i = 0; i < 2; i++)
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: i == 1 ? 4 : 0,
              right: i == 0 ? 4 : 0,
            ),
            child: _frame(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _name(i),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: i == 0 ? teal : coral,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (_view.priority == i)
                        const Tooltip(
                          message: '同拍先出牌',
                          child: Icon(Icons.bolt, color: brass, size: 16),
                        ),
                    ],
                  ),
                  Text(
                    '${hp[i]} / ${_view.maxHp[i]}${guard[i] > 0 ? '  ·  盾 ${guard[i]}' : ''}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 7),
                  LinearProgressIndicator(
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(4),
                    value: hp[i] / _view.maxHp[i],
                    color: i == 0 ? teal : coral,
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );

  Widget _planning() {
    final hand = _view.hand;
    final slots = _placed;
    final seatColor = _view.seat == 0 ? teal : coral;
    final gaps = {
      for (var i = 1; i < 4; i++)
        if (slots[i] < 0 &&
            slots[i - 1] >= 0 &&
            slots[i + 1] >= 0 &&
            (!_view.solo || _view.intent[i] >= 0))
          i,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _health(_view.hp),
        const SizedBox(height: 12),
        _frame(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(
                '第 ${_view.round} 轮',
                '能量 ${_view.energy - _cost} / ${_view.energy}',
              ),
              const SizedBox(height: 9),
              if (_view.solo) ...[
                const Text('敌方意图', style: TextStyle(color: coral)),
                const SizedBox(height: 4),
                _lane(_view.intent, color: coral),
                const SizedBox(height: 9),
              ],
              Text(
                '${_name(_view.seat)} · 排牌',
                style: TextStyle(color: seatColor),
              ),
              const SizedBox(height: 4),
              _lane(slots, color: seatColor, editable: true, gaps: gaps),
              const SizedBox(height: 8),
              Text(
                gaps.isEmpty
                    ? '点手牌再点一拍，也可以长按拖动。'
                    : '${_view.solo ? '已形成' : '可能形成'}留隙 · 第 ${gaps.map((i) => i + 1).join('、')} 拍',
                style: TextStyle(
                  color: gaps.isEmpty ? dim : brass,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 13),
        _heading('手牌', '选择要排入时序的牌'),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, bounds) {
            final wide = bounds.maxWidth >= 680;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < hand.length; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: i == hand.length - 1 ? 0 : 5,
                      ),
                      child: LongPressDraggable<int>(
                        data: i,
                        feedback: SizedBox(
                          width: 83,
                          child: CardFace(
                            id: hand[i],
                            card: cards[hand[i]],
                            compact: true,
                            selected: true,
                          ),
                        ),
                        child: CardFace(
                          key: ValueKey('hand-$i'),
                          id: hand[i],
                          card: cards[hand[i]],
                          compact: !wide,
                          artAspectRatio: wide ? 1.85 : null,
                          selected: i == _selected,
                          assigned: _plan.contains(i)
                              ? _plan.indexOf(i) + 1
                              : null,
                          onTap: () => setState(
                            () => _selected = _selected == i ? empty : i,
                          ),
                          onDetail: wide
                              ? null
                              : () => showPrint(
                                  context,
                                  cards,
                                  hand[i],
                                  widget.foil,
                                ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (_selected >= 0 && MediaQuery.sizeOf(context).width < 680)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${cards[hand[_selected]].name} · ${cards[hand[_selected]].main}\n隙效 · ${cards[hand[_selected]].link}',
              style: const TextStyle(color: parchment, fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 6,
          children: [
            if (_view.solo)
              OutlinedButton(
                onPressed: _preview.isEmpty ? null : () => _planReport(),
                child: const Text('预演五拍'),
              ),
            TextButton(
              onPressed: _plan.any((i) => i >= 0)
                  ? () => setState(() {
                      _plan.fillRange(0, 5, empty);
                      _selected = empty;
                      _refreshPreview();
                    })
                  : null,
              child: const Text('清空排牌'),
            ),
            FilledButton(
              key: const ValueKey('lock-plan'),
              onPressed: _submit,
              child: Text(_view.solo ? '开始结算' : '封存出牌'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _lane(
    List<int> values, {
    required Color color,
    bool editable = false,
    Set<int> gaps = const {},
    int active = -1,
  }) => Row(
    children: [
      for (var i = 0; i < 5; i++)
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == 4 ? 0 : 5),
            child: editable
                ? DragTarget<int>(
                    onAcceptWithDetails: (details) => _arrange(i, details.data),
                    builder: (context, dragging, _) => _slot(
                      values[i],
                      i,
                      color,
                      gaps.contains(i),
                      active == i || dragging.isNotEmpty,
                      () => _arrange(i, _selected),
                    ),
                  )
                : _slot(
                    values[i],
                    i,
                    color,
                    false,
                    active == i,
                    values[i] < 0
                        ? null
                        : () =>
                              showPrint(context, cards, values[i], widget.foil),
                  ),
          ),
        ),
    ],
  );

  Widget _slot(
    int id,
    int index,
    Color color,
    bool gap,
    bool active,
    VoidCallback? tap,
  ) {
    final border = gap || active ? brass : edge;
    return Semantics(
      button: tap != null,
      label:
          '第 ${index + 1} 拍，${gap
              ? '留隙'
              : id < 0
              ? '空'
              : cards[id].name}',
      child: Material(
        color: gap ? const Color(0xff3b3226) : night,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(color: border, width: active ? 2 : 1),
        ),
        child: InkWell(
          key: ValueKey('beat-${color.toARGB32()}-$index'),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              children: [
                Text(
                  '${index + 1}',
                  style: TextStyle(color: active ? brass : dim, fontSize: 11),
                ),
                Text(
                  gap
                      ? '隙'
                      : id < 0
                      ? '·'
                      : cards[id].name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: gap
                        ? brass
                        : id < 0
                        ? dim
                        : color,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _planReport() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('出牌预演'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < _preview.length; i++) _report(_preview[i], i),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('继续排牌'),
        ),
      ],
    ),
  );

  Widget _reveal() {
    final index = _lastBeat;
    final visible = index >= 0 ? _beats[index] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _health(
          visible?.hp ?? _before ?? _view.hp,
          visible?.guard ?? const [0, 0],
        ),
        const SizedBox(height: 12),
        _frame(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading('第 ${_view.round} 轮', _revealed ? '结算完成' : '正在揭牌'),
              const SizedBox(height: 10),
              Text(_view.rival, style: const TextStyle(color: coral)),
              const SizedBox(height: 4),
              FadeTransition(
                opacity: _revealOpacity,
                child: _lane(_view.secondPlan, color: coral, active: index),
              ),
              const SizedBox(height: 9),
              const Text('青弦', style: TextStyle(color: teal)),
              const SizedBox(height: 4),
              FadeTransition(
                opacity: _revealOpacity,
                child: _lane(_view.firstPlan, color: teal, active: index),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (!_revealed)
              TextButton(
                onPressed: () => _motion.value = 1,
                child: const Text('跳过动画'),
              ),
            FilledButton(
              key: const ValueKey('advance'),
              onPressed: _revealed ? () => _record([1]) : null,
              child: Text(_view.winner < 0 ? '下一轮' : '查看结果'),
            ),
          ],
        ),
        for (var i = index; i >= 0; i--) _report(_beats[i], i),
      ],
    );
  }

  Widget _report(BeatResult result, int index) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: _frame(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading('第 ${index + 1} 拍', '生命 ${result.hp.join(' : ')}'),
          if (result.events.isEmpty)
            const Text('双方留空', style: TextStyle(color: dim)),
          for (final event in result.events)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                event,
                style: TextStyle(
                  color: event.contains('隙') ? brass : parchment,
                  fontSize: 13,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _workshop() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading('更换一张牌', '生命 ${_view.hp[0]} / ${_view.maxHp[0]}'),
      const SizedBox(height: 7),
      const Text('选择战利品，再选一张旧牌替换。换牌后回复 6 生命。', style: TextStyle(color: dim)),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _view.rewards.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: CardFace(
                  id: _view.rewards[i],
                  card: cards[_view.rewards[i]],
                  selected: _reward == i,
                  onTap: () => setState(() => _reward = i),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 14),
      _heading('当前牌组', '10 张'),
      const SizedBox(height: 7),
      Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          for (var i = 0; i < _view.deck.length; i++)
            ActionChip(
              label: Text(cards[_view.deck[i]].name),
              onPressed: _reward < 0 ? null : () => _replace(i),
            ),
        ],
      ),
      const SizedBox(height: 14),
      OutlinedButton(
        onPressed: () => _record([2, -1, -1]),
        child: const Text('休整 · 回复 12 生命'),
      ),
    ],
  );

  Future<void> _replace(int index) async {
    final chosen = _reward;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认换牌'),
        content: Text(
          '${cards[_view.deck[index]].name} → ${cards[_view.rewards[chosen]].name}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('换牌并前进'),
          ),
        ],
      ),
    );
    if (mounted && ok == true) _record([2, chosen, index]);
  }

  Widget _final() => _frame(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Image(image: riftbornMark, width: 70, height: 70),
        const SizedBox(height: 12),
        Text(
          _view.winner == 2
              ? '此局平手'
              : _view.solo
              ? _view.winner == 0
                    ? '远征完成'
                    : '远征止步于${_view.rival}'
              : '${_name(_view.winner)}获胜',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 14),
        _health(_view.hp),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('返回大厅'),
        ),
      ],
    ),
  );

  Widget _heading(String label, String note) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
      Text(note, style: const TextStyle(color: dim, fontSize: 12)),
    ],
  );

  Widget _frame(Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      color: panel,
      border: Border.all(color: edge),
      borderRadius: BorderRadius.circular(17),
    ),
    child: Padding(padding: const EdgeInsets.all(11), child: child),
  );
}
