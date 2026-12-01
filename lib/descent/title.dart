import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../battle/lobby.dart';
import '../display.dart';
import '../src/rust/api/descent.dart';
import '../src/rust/frb_generated.dart';
import 'audio.dart';
import 'campaign.dart';
import 'run.dart';
import 'style.dart';

class DescentTitle extends StatefulWidget {
  const DescentTitle({super.key, this.store});
  final SharedPreferencesAsync? store;

  @override
  State<DescentTitle> createState() => _DescentTitleState();
}

class _DescentTitleState extends State<DescentTitle>
    with WidgetsBindingObserver {
  late final _store = widget.store ?? SharedPreferencesAsync();
  late final _archive = DescentArchive(_store);
  late final _dailyArchive = DescentArchive(
    _store,
    storageKey: 'riftborn.descent.daily',
  );
  late final _audio = DescentAudio(_store);
  late List<DescentCard> _cards;
  late List<DescentRelic> _relics;
  Campaign? _campaign;
  bool _ready = false;
  bool _busy = false;
  bool _classicOpen = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_audio.load());
    unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _audio.suspend(
      _classicOpen ||
          state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden,
    );
  }

  Future<void> _load() async {
    try {
      if (!RustLib.instance.initialized) await RustLib.init();
      _cards = descentCards();
      _relics = descentRelics();
      Campaign? saved;
      String? warning;
      try {
        saved = await _archive.restore();
      } catch (error) {
        debugPrint('Descent restore: $error');
        warning = '无法读取远征存档。';
      }
      if (!mounted) {
        saved?.dispose();
        return;
      }
      setState(() {
        _ready = true;
        _campaign = saved;
        _message = warning;
      });
      unawaited(_preloadBattleArt());
    } catch (error) {
      debugPrint('Descent initialization: $error');
      if (mounted) setState(() => _message = '规则引擎加载失败。');
    }
  }

  Future<void> _preloadBattleArt() async {
    final assets = {
      tracksArt,
      for (var kind = 0; kind < 6; kind++) foeArt(kind),
      for (final card in _cards) cardArt(card.art),
    };
    for (final asset in assets) {
      if (!mounted) return;
      await precacheImage(AssetImage(asset), context);
    }
  }

  Future<void> _new() async {
    if (_busy || !_ready) return;
    final loadout = await showDialog<(int, DescentEcho)>(
      context: context,
      builder: (context) => _KitPicker(
        cards: _cards,
        replacing: _campaign != null && !_campaign!.finished,
      ),
    );
    if (!mounted || loadout == null) return;
    final (kit, echo) = loadout;
    setState(() => _busy = true);
    try {
      final fresh = await _archive.create(kit, echo: echo);
      if (!mounted) {
        fresh.dispose();
        return;
      }
      _campaign?.dispose();
      setState(() {
        _campaign = fresh;
        _message = null;
        _busy = false;
      });
      await _resume();
    } catch (error) {
      debugPrint('Descent create: $error');
      if (mounted) {
        setState(() {
          _message = '无法写入远征存档，请重试。';
          _busy = false;
        });
      }
    }
  }

  Future<void> _open(Campaign campaign, {DailyShift? shift}) async {
    final route = MaterialPageRoute<void>(
      builder: (_) => DescentRun(
        campaign: campaign,
        cards: _cards,
        relics: _relics,
        audio: _audio,
        shift: shift,
      ),
    );
    await Navigator.of(context).push(route);
    await route.completed;
    if (mounted) setState(() {});
  }

  Future<void> _resume() async {
    if (_campaign case final campaign?) await _open(campaign);
  }

  Future<void> _practice() async {
    if (_busy || !_ready) return;
    setState(() => _busy = true);
    try {
      while (true) {
        if (!mounted) return;
        final drill = await showDialog<TacticalDrill>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('战术演练'),
            children: [
              for (final (index, drill) in TacticalDrill.values.indexed)
                ListTile(
                  key: ValueKey('descent-drill-$index'),
                  leading: Icon(switch (drill) {
                    TacticalDrill.charge => Icons.swap_horiz,
                    TacticalDrill.sweep => Icons.waves,
                    TacticalDrill.ward => Icons.shield_outlined,
                    TacticalDrill.collision => Icons.crisis_alert,
                  }, color: jade),
                  title: Text(drill.title),
                  subtitle: Text(drill.goal),
                  onTap: () => Navigator.pop(context, drill),
                ),
            ],
          ),
        );
        if (drill == null || !mounted) return;
        bool retry;
        do {
          final run = Campaign.practice(drill);
          final route = MaterialPageRoute<bool>(
            builder: (_) => DescentRun(
              campaign: run,
              cards: _cards,
              relics: _relics,
              audio: _audio,
            ),
          );
          try {
            retry = await Navigator.of(context).push(route) == true;
            await route.completed;
          } finally {
            run.dispose();
          }
        } while (retry && mounted);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _daily() async {
    if (_busy || !_ready) return;
    final shift = DailyShift(DateTime.now());
    setState(() => _busy = true);
    Campaign? run;
    try {
      run = await _dailyArchive.restore();
      if (run != null && run.view.seed != shift.seed) {
        run.dispose();
        run = null;
      }
      if (!mounted) return;
      if (run == null) {
        final (name, icon, tint, text) = echoInfo(shift.echo);
        final start = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('每日轮值'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${shift.label} UTC', style: mono(13, color: copper)),
                const SizedBox(height: 12),
                Text(toolkits[shift.kit], style: display(21)),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(icon, color: tint),
                  title: Text('折返 · $name'),
                  subtitle: Text(text),
                ),
                const Text('同一天使用相同的装备、路线与抽牌种子。轮值有独立进度，每天只能结算一次。'),
              ],
            ),
            actions: [
              ShaftButton('返回', onPressed: () => Navigator.pop(context)),
              ShaftButton(
                '开始轮值',
                key: const ValueKey('descent-daily-confirm'),
                primary: true,
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
        );
        if (start != true || !mounted) return;
        run = await _dailyArchive.create(
          shift.kit,
          seed: shift.seed,
          echo: shift.echo,
        );
      }
      if (mounted) await _open(run, shift: shift);
    } catch (error) {
      debugPrint('Descent daily: $error');
      if (mounted) setState(() => _message = '无法读取或写入轮值存档。');
    } finally {
      run?.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _audio.dispose();
    _campaign?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 800;
        final artAlignment = wide
            ? const Alignment(.4, .08)
            : const Alignment(.64, -.09);
        return Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(shaftArt, fit: BoxFit.cover, alignment: artAlignment),
            RepaintBoundary(
              child: CustomPaint(painter: _PortalLight(artAlignment)),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: wide
                    ? const LinearGradient(
                        colors: [
                          Color(0xf90e1516),
                          Color(0xd9141c1b),
                          Color(0x45141c1b),
                          Color(0x11141c1b),
                        ],
                        stops: [0, .33, .60, 1],
                      )
                    : const LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Color(0xff0e1516),
                          Color(0xe20f1717),
                          Color(0x34141c1b),
                        ],
                        stops: [0, .49, 1],
                      ),
              ),
            ),
            SafeArea(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        box.maxHeight - MediaQuery.paddingOf(context).vertical,
                  ),
                  child: Align(
                    alignment: wide
                        ? const Alignment(-.78, .05)
                        : Alignment.bottomLeft,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        wide ? 44 : 23,
                        wide ? 34 : 112,
                        20,
                        wide ? 34 : 24,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: _menu(wide),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 13,
              top: MediaQuery.paddingOf(context).top + 8,
              child: Row(
                children: [
                  IconButton(
                    tooltip: '显示与渲染',
                    onPressed: () => showDisplayDetails(context),
                    icon: const Icon(Icons.monitor_outlined, size: 20),
                  ),
                  AudioControl(_audio),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _menu(bool wide) {
    final saved = _campaign;
    final running = saved != null && !saved.finished;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'RIFTBORN',
          style: mono(wide ? 17 : 13, color: jade).copyWith(letterSpacing: 4),
        ),
        const SizedBox(height: 5),
        Text(
          '隙生',
          style: display(wide ? 102 : 66).copyWith(
            height: 1.04,
            shadows: const [Shadow(color: Colors.black, blurRadius: 28)],
          ),
        ),
        const SizedBox(height: 5),
        Text('裂门之下', style: display(wide ? 33 : 25, color: copper)),
        const SizedBox(height: 15),
        Container(
          width: 72,
          height: 2,
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [jade, Colors.transparent]),
          ),
        ),
        const SizedBox(height: 13),
        const Text(
          '推拉敌人穿越裂门，再用折返重排战线。',
          style: TextStyle(color: chalk, fontSize: 14, height: 1.55),
        ),
        const SizedBox(height: 21),
        SizedBox(
          width: 240,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (running) ...[
                ShaftButton(
                  '继续远征',
                  key: const ValueKey('descent-resume'),
                  icon: Icons.play_arrow,
                  primary: true,
                  onPressed: _busy ? null : _resume,
                ),
                const SizedBox(height: 7),
              ],
              ShaftButton(
                '开始远征',
                key: const ValueKey('descent-new'),
                icon: Icons.arrow_downward,
                primary: !running,
                onPressed: _ready && !_busy ? _new : null,
              ),
              const SizedBox(height: 7),
              ShaftButton(
                '每日轮值',
                key: const ValueKey('descent-daily'),
                icon: Icons.event_outlined,
                onPressed: _ready && !_busy ? _daily : null,
              ),
              const SizedBox(height: 7),
              ShaftButton(
                '战术演练',
                key: const ValueKey('descent-practice'),
                icon: Icons.gps_fixed,
                onPressed: _ready && !_busy ? _practice : null,
              ),
              const SizedBox(height: 7),
              ShaftButton(
                '玩法手册',
                icon: Icons.menu_book_outlined,
                onPressed: () => showDescentRules(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: _ready && !_busy
              ? () async {
                  _classicOpen = true;
                  _audio.suspend(true);
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => BattleLobby(store: widget.store),
                    ),
                  );
                  _classicOpen = false;
                  if (mounted &&
                      WidgetsBinding.instance.lifecycleState ==
                          AppLifecycleState.resumed) {
                    _audio.suspend(false);
                  }
                }
              : null,
          icon: const Icon(Icons.history, size: 18),
          label: const Text('经典裂纹与联机'),
        ),
        if (!_ready && _message == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: SizedBox(
              width: 89,
              child: LinearProgressIndicator(minHeight: 2),
            ),
          ),
        if (_message case final text?)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(text, style: const TextStyle(color: danger)),
          ),
      ],
    );
  }
}

class _PortalLight extends CustomPainter {
  const _PortalLight(this.alignment);

  final Alignment alignment;

  @override
  void paint(Canvas canvas, Size size) {
    const imageSize = Size(1500, 900);
    final fit = applyBoxFit(BoxFit.cover, imageSize, size);
    final crop = alignment.inscribe(fit.source, Offset.zero & imageSize);
    final zoom = fit.destination.width / crop.width;
    final center = (const Offset(1048, 366) - crop.topLeft) * zoom;
    final halo = Rect.fromCenter(
      center: center,
      width: 490 * zoom,
      height: 480 * zoom,
    );
    canvas.drawOval(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0x3191f7d2),
            const Color(0x194aebbc),
            Colors.transparent,
          ],
          stops: const [0, .59, 1],
        ).createShader(halo),
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(zoom, zoom);
    final spark = Paint();
    final random = math.Random(247);
    for (var index = 0; index < 52; index++) {
      final angle = random.nextDouble() * 2 * math.pi;
      final radius = 43 + random.nextDouble() * 153;
      final point = Offset(
        math.cos(angle) * radius * .83,
        math.sin(angle) * radius * 1.09,
      );
      if (point.dx > 120 && point.dy.abs() < 145) continue;
      final brightness = .16 + random.nextDouble() * .59;
      final width = .8 + random.nextDouble() * 2.0;
      final tint = index % 7 == 0 ? copper : jade;
      spark.color = tint.withValues(alpha: brightness * .18);
      canvas.drawCircle(point, width * 2.1, spark);
      spark.color = tint.withValues(alpha: brightness);
      canvas.drawCircle(point, width, spark);
    }
    final trace = Path()
      ..moveTo(-42, -145)
      ..cubicTo(-89, -89, 69, -95, 19, -44)
      ..cubicTo(-31, 7, -64, 31, 9, 63)
      ..cubicTo(45, 78, 42, 94, -11, 135);
    spark
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 12
      ..color = const Color(0x1391f7d2);
    canvas.drawPath(trace, spark);
    spark
      ..strokeWidth = 1.6
      ..color = const Color(0x9491f7d2);
    canvas.drawPath(trace, spark);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PortalLight old) => old.alignment != alignment;
}

class _KitPicker extends StatefulWidget {
  const _KitPicker({required this.cards, required this.replacing});
  final List<DescentCard> cards;
  final bool replacing;

  @override
  State<_KitPicker> createState() => _KitPickerState();
}

class _KitPickerState extends State<_KitPicker> {
  int _kit = 0;
  DescentEcho _echo = DescentEcho.sweep;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('选择下井装备'),
    content: SizedBox(
      width: 485,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < toolkits.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: iron,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                    side: BorderSide(color: index == _kit ? jade : edge),
                  ),
                  child: InkWell(
                    onTap: () => setState(() => _kit = index),
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Row(
                        children: [
                          Icon(
                            index == _kit
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: jade,
                            size: 18,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(toolkits[index], style: display(17)),
                                const SizedBox(height: 4),
                                Text(
                                  kitDescriptions[index],
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: nickel,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 7),
            LayoutBuilder(
              builder: (context, box) => Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final id in _kit == 0 ? [1, 2, 7] : [8, 9, 10])
                    SizedBox(
                      width: ((box.maxWidth - 14) / 3).clamp(50, 136),
                      height: 122,
                      child: CardFace(card: widget.cards[id], id: id),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('选择折返模组', style: display(17)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 4,
              children: [
                for (final echo in DescentEcho.values)
                  ChoiceChip(
                    key: ValueKey('descent-module-${echo.index}'),
                    label: Text(echoInfo(echo).$1),
                    avatar: Icon(
                      echoInfo(echo).$2,
                      size: 15,
                      color: echoInfo(echo).$3,
                    ),
                    selected: _echo == echo,
                    onSelected: (_) => setState(() => _echo = echo),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              echoInfo(_echo).$4,
              style: TextStyle(color: echoInfo(_echo).$3),
            ),
            if (widget.replacing)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  '开始后会覆盖正在进行的裂门远征。',
                  style: TextStyle(color: copper),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      ShaftButton('返回', onPressed: () => Navigator.pop(context)),
      ShaftButton(
        widget.replacing ? '覆盖并下井' : '进入矿井',
        key: const ValueKey('descent-kit-confirm'),
        primary: true,
        onPressed: () => Navigator.pop(context, (_kit, _echo)),
      ),
    ],
  );
}
