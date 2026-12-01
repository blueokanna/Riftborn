import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/session.dart';
import '../game/visuals.dart';
import '../render/aurora_motion.dart';
import '../render/fold_atlas.dart';
import '../render/habitat.dart';
import '../render/life_outline.dart';
import '../src/rust/api/game.dart' as r;
import 'hand.dart';

class MatchPage extends StatefulWidget {
  const MatchPage({super.key, required this.session});
  final Session session;
  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  Session get game => widget.session;
  late final motion = AuroraMotion(this);
  final field = GlobalKey<HabitatState>();
  final scoreKeys = [GlobalKey(), GlobalKey()];
  FoldAtlas? atlas;
  bool _foreground = true,
      _modal = false,
      _reduce = false,
      _tickerEnabled = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    game.addListener(_change);
    _bake();
  }

  Future<void> _bake() async {
    final a = await FoldAtlas.bake(game.catalog);
    if (!mounted) {
      a?.image.dispose();
      return;
    }
    setState(() => atlas = a);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _configure();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _configure();
  }

  void _configure() => motion.configure(
    visible: _foreground && !_modal && _tickerEnabled,
    reduce: _reduce,
    living:
        !game.finished &&
        (game.table.regions.any((l) => !l.shell) ||
            (game.forecast?.births.isNotEmpty ?? false)),
  );
  void _change() {
    _configure();
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    game.removeListener(_change);
    motion.dispose();
    atlas?.image.dispose();
    super.dispose();
  }

  void _confirm() {
    if (game.forecast?.rule == r.Rule.legal) {
      HapticFeedback.selectionClick();
      SystemSound.play(SystemSoundType.click);
      game.confirm();
    }
  }

  Future<T?> _sheet<T>(Widget child) async {
    _modal = true;
    _configure();
    try {
      return await showModalBottomSheet<T>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 540),
        builder: (context) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(26, 0, 26, 28),
          child: child,
        ),
      );
    } finally {
      if (mounted) {
        _modal = false;
        _configure();
      }
    }
  }

  Future<void> _restart() async {
    final yes = await _sheet<bool>(
      Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('重新开局？', style: _heading),
            const SizedBox(height: 8),
            const Text('当前对局的画境、分数和存档将被替换。'),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('继续本局'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('重新开局'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (yes == true && mounted) game.restart();
  }

  void _guide() => _sheet<void>(
    const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('画境手册', style: _heading),
        SizedBox(height: 12),
        _Note(
          Icons.polyline_rounded,
          '接合',
          '选取手牌，拖到画境或点选落点。亮点是接口，两个接口可以拼接。旋转一次为 90°。',
        ),
        _Note(
          Icons.water_drop_outlined,
          '围合',
          '围住至少两格空白就会诞生生命。2–3 格值 1 分，4–7 格值 2 分，8 格起值 3 分。生命身上的圆点表示分值，颜色属于完成围合的人。',
        ),
        _Note(
          Icons.open_with,
          '移动',
          '点选公共景物后可移动或旋转。每片景物只能移动一次，方扣表示已固定。边界改变会让旧生命流失。',
        ),
        _Note(
          Icons.spa_outlined,
          '采集',
          '生命经过对手一次行动后成熟。采集会收获自己所有成熟生命，空壳保留到边界改变。没有可收获生命时可以静候。',
        ),
        _Note(Icons.flag_outlined, '终局', '双方各行动 12 次，已采集的总分决定胜负。平分即和局。'),
        Text(
          '键盘 · 1–3 选牌，方向键移动，R 旋转，Enter 落定，Esc 取消。',
          style: TextStyle(color: muted),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bindings = <ShortcutActivator, VoidCallback>{
      for (var i = 0; i < 3; i++)
        SingleActivator(
          [
            LogicalKeyboardKey.digit1,
            LogicalKeyboardKey.digit2,
            LogicalKeyboardKey.digit3,
          ][i],
        ): () =>
            game.selectHand(i),
      const SingleActivator(LogicalKeyboardKey.keyR): () =>
          game.position(rotation: (game.draft?.rotation ?? 0) + 1),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
          game.position(x: (game.draft?.x ?? 0) - 1),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
          game.position(x: (game.draft?.x ?? 0) + 1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          game.position(y: (game.draft?.y ?? 0) - 1),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          game.position(y: (game.draft?.y ?? 0) + 1),
      const SingleActivator(LogicalKeyboardKey.escape): game.cancel,
      const SingleActivator(LogicalKeyboardKey.enter): _confirm,
    };
    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, view) {
                final wide = view.maxWidth >= 830 && view.maxHeight >= 440;
                final pad = wide ? 28.0 : 14.0;
                final board = _Board(
                  session: game,
                  field: field,
                  motion: motion,
                  scoreKeys: scoreKeys,
                );
                final panel = _panel(wide);
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1420),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        pad,
                        wide ? 19 : 8,
                        pad,
                        wide ? 20 : 8,
                      ),
                      child: Column(
                        children: [
                          _header(wide),
                          SizedBox(height: wide ? 18 : 6),
                          Expanded(
                            child: wide
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(flex: 17, child: board),
                                      const SizedBox(width: 22),
                                      Expanded(
                                        flex: 9,
                                        child: SingleChildScrollView(
                                          child: panel,
                                        ),
                                      ),
                                    ],
                                  )
                                : LayoutBuilder(
                                    builder: (context, space) {
                                      final height = math.min(
                                        space.maxWidth * 1.06,
                                        math.max(260.0, space.maxHeight - 246),
                                      );
                                      return ListView(
                                        padding: EdgeInsets.zero,
                                        children: [
                                          SizedBox(
                                            height: height,
                                            child: board,
                                          ),
                                          const SizedBox(height: 10),
                                          panel,
                                        ],
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(bool wide) => Row(
    children: [
      Container(
        width: wide ? 54 : 42,
        height: wide ? 54 : 42,
        decoration: BoxDecoration(
          color: forest,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(wide ? 23 : 17),
            bottomRight: Radius.circular(wide ? 23 : 17),
            topRight: const Radius.circular(8),
            bottomLeft: const Radius.circular(8),
          ),
        ),
        child: const Icon(Icons.spa_rounded, color: moss, size: 29),
      ),
      const SizedBox(width: 12),
      Text(
        '隙生',
        style: TextStyle(
          fontSize: wide ? 33 : 25,
          fontWeight: FontWeight.w900,
          letterSpacing: 3,
          color: ink,
        ),
      ),
      const SizedBox(width: 10),
      const Text(
        'RIFTBORN',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 2.5,
          color: muted,
        ),
      ),
      const Spacer(),
      if (wide)
        const Padding(
          padding: EdgeInsets.only(right: 14),
          child: Text('本地双人', style: TextStyle(color: muted)),
        ),
      IconButton.filledTonal(
        tooltip: '画境手册',
        onPressed: _guide,
        icon: const Icon(Icons.menu_book_rounded),
      ),
      IconButton(
        tooltip: '重新开局',
        onPressed: _restart,
        icon: const Icon(Icons.refresh_rounded),
      ),
    ],
  );

  Widget _panel(bool wide) {
    final turn = game.table.turn,
        ended = game.finished,
        m = game.draft,
        f = game.forecast;
    final who = players[game.player];
    final active = m != null && m.verb != r.Verb.gather;
    final pending = game.readyPoints;
    String note;
    IconData icon;
    if (ended) {
      note = '青苔 ${game.table.scores[0]} 分  ·  琥珀 ${game.table.scores[1]} 分';
      icon = Icons.flag_rounded;
    } else if (f != null && f.rule != r.Rule.legal) {
      note = reason(f.rule);
      icon = Icons.adjust_rounded;
    } else if (f != null) {
      final details = <String>[];
      for (final l in f.births) {
        details.add('$who诞生 ${l.points} 分生命');
      }
      for (final l in f.losses) {
        details.add(
          '${players[l.owner]}流失 ${l.points} 分${turn >= l.born + 2 ? '成熟' : ''}生命',
        );
      }
      if (m?.verb == r.Verb.gather) {
        details.add(
          f.harvest.isEmpty
              ? '静候一回合，对手的生命可能成熟'
              : '采集 ${f.harvest.length} 只生命，共 $pending 分',
        );
      }
      note = details.isEmpty ? '接口吻合，现有生命保留' : details.join(' · ');
      icon = Icons.visibility_outlined;
    } else if (game.lastTurn != null) {
      final d = game.lastTurn!;
      note = d.harvest.isNotEmpty
          ? '已采集 ${d.harvest.fold<int>(0, (sum, l) => sum + l.points)} 分 · 轮到$who'
          : d.births.isNotEmpty
          ? '新生 ${d.births.length} 只 · 轮到$who回应'
          : d.losses.isNotEmpty
          ? '流失 ${d.losses.length} 只 · 轮到$who'
          : '轮到$who，选取手牌或移动公共景物';
      icon = Icons.eco_outlined;
    } else {
      note = turn == 0 ? '选取弯月，试着围住中央的空白。' : '选取手牌、移动公共景物，或查看本回合可采集的生命。';
      icon = Icons.touch_app_outlined;
    }
    final title = ended
        ? (game.table.scores[0] == game.table.scores[1]
              ? '此局和鸣'
              : '${players[game.table.scores[0] > game.table.scores[1] ? 0 : 1]}获胜')
        : '$who的回合';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
            wide ? 20 : 14,
            wide ? 20 : 10,
            wide ? 20 : 14,
            wide ? 16 : 10,
          ),
          decoration: BoxDecoration(
            color: const Color(0xffe5eadc),
            borderRadius: BorderRadius.circular(wide ? 28 : 20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: wide ? 28 : 20,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ),
                  Text(
                    '${math.min(turn + 1, game.table.limit).toString().padLeft(2, '0')} / ${game.table.limit}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: muted,
                      letterSpacing: .8,
                    ),
                  ),
                ],
              ),
              if (wide) const SizedBox(height: 10),
              if (wide)
                LinearProgressIndicator(
                  value: turn / game.table.limit,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: const Color(0xffcbd7c5),
                  color: forest,
                ),
            ],
          ),
        ),
        SizedBox(height: wide ? 22 : 8),
        if (!ended) ...[
          if (wide)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('景物手牌', style: _heading),
            ),
          Hand(
            game: game,
            atlas: atlas,
            drag: (p) => field.currentState?.fromHand(p),
            tall: wide,
          ),
        ],
        if (ended) ...[
          _Gallery(game: game),
          FilledButton.icon(
            onPressed: game.restart,
            icon: const Icon(Icons.replay),
            label: const Text('再育一局'),
          ),
        ],
        SizedBox(height: wide ? 16 : 7),
        Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: muted),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  note,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!ended) ...[
          SizedBox(height: wide ? 16 : 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (m != null)
                FilledButton.icon(
                  key: const ValueKey('commit'),
                  onPressed: f?.rule == r.Rule.legal ? _confirm : null,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('确认落定'),
                ),
              if (active)
                IconButton.filledTonal(
                  tooltip: '旋转 90°',
                  onPressed: () => game.position(rotation: m.rotation + 1),
                  icon: const Icon(Icons.rotate_90_degrees_cw_outlined),
                ),
              if (m != null)
                IconButton(
                  tooltip: '取消候选',
                  onPressed: game.cancel,
                  icon: const Icon(Icons.close),
                ),
              if (m == null)
                FilledButton.tonalIcon(
                  onPressed: game.gather,
                  icon: Icon(
                    pending > 0
                        ? Icons.spa_outlined
                        : Icons.hourglass_empty_rounded,
                  ),
                  label: Text(pending > 0 ? '采集 · $pending 分' : '静候一回合'),
                ),
            ],
          ),
        ],
        if (!ended && wide) ...[
          const SizedBox(height: 20),
          const Divider(height: 1),
          _Gallery(game: game),
        ],
        if (game.storageNotice != null)
          Text(game.storageNotice!, style: const TextStyle(color: muted)),
      ],
    );
  }
}

const _heading = TextStyle(
  fontSize: 20,
  fontWeight: FontWeight.w800,
  color: ink,
);

class _Note extends StatelessWidget {
  const _Note(this.icon, this.title, this.text);
  final IconData icon;
  final String title, text;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: forest),
    title: Text(title),
    subtitle: Text(text),
  );
}

class _Board extends StatelessWidget {
  const _Board({
    required this.session,
    required this.field,
    required this.motion,
    required this.scoreKeys,
  });
  final Session session;
  final GlobalKey<HabitatState> field;
  final AuroraMotion motion;
  final List<GlobalKey> scoreKeys;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: forest,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 0),
          child: Row(
            children: [
              const Icon(Icons.grain_rounded, color: moss, size: 21),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  '共生画境',
                  style: TextStyle(
                    color: paper,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
              ),
              for (var i = 0; i < 2; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 5),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: owners[i].withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      key: scoreKeys[i],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      child: Text(
                        '${players[i]}  ${session.table.scores[i]}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: owners[i],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Habitat(
            key: field,
            session: session,
            motion: motion,
            scorePosition: (i) {
              final box =
                  scoreKeys[i].currentContext?.findRenderObject() as RenderBox?;
              return box == null || !box.hasSize
                  ? null
                  : box.localToGlobal(box.size.center(Offset.zero));
            },
          ),
        ),
      ],
    ),
  );
}

class _Gallery extends StatelessWidget {
  const _Gallery({required this.game});
  final Session game;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '采集册  ·  ${game.table.gallery.length}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: muted,
          ),
        ),
        if (game.table.gallery.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 7),
            child: Text(
              '采集后，生命的轮廓会留在这里。',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final l in game.table.gallery)
                  Tooltip(
                    message: '${players[l.owner]} · ${l.points} 分',
                    child: CustomPaint(
                      size: const Size(40, 28),
                      painter: _Silhouette(l, game.table.side),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Silhouette extends CustomPainter {
  _Silhouette(this.life, this.side);
  final r.Life life;
  final int side;
  @override
  void paint(Canvas c, Size size) {
    final p = LifeOutline(life, side).membrane;
    final b = p.getBounds();
    final s = math.min(
      (size.width - 6) / b.width,
      (size.height - 6) / b.height,
    );
    c.translate(size.width / 2, size.height / 2);
    c.scale(s);
    c.translate(-b.center.dx, -b.center.dy);
    c.drawPath(
      p,
      Paint()..color = Color.lerp(owners[life.owner], forest, .45)!,
    );
  }

  @override
  bool shouldRepaint(_Silhouette old) =>
      life.id != old.life.id || life != old.life;
}
