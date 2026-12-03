import 'dart:async';

import 'package:flutter/material.dart';

import '../src/rust/api/descent.dart';
import 'audio.dart';
import 'campaign.dart';
import 'fight.dart';
import 'route.dart';
import 'style.dart';

class DescentRun extends StatefulWidget {
  const DescentRun({
    super.key,
    required this.campaign,
    required this.cards,
    required this.relics,
    required this.audio,
    this.shift,
  });
  final Campaign campaign;
  final List<DescentCard> cards;
  final List<DescentRelic> relics;
  final DescentAudio audio;
  final DailyShift? shift;

  @override
  State<DescentRun> createState() => _DescentRunState();
}

class _DescentRunState extends State<DescentRun> {
  late DescentPhase _shown = _phase;
  Timer? _finishMotion;
  Campaign get campaign => widget.campaign;
  List<DescentCard> get cards => widget.cards;
  List<DescentRelic> get relics => widget.relics;
  DescentAudio get audio => widget.audio;
  DailyShift? get shift => widget.shift;
  DescentPhase get _phase => switch (campaign.drill?.result(campaign.view)) {
    true => DescentPhase.won,
    false => DescentPhase.lost,
    null => campaign.view.phase,
  };

  @override
  void initState() {
    super.initState();
    campaign.addListener(_changed);
  }

  @override
  void dispose() {
    campaign.removeListener(_changed);
    _finishMotion?.cancel();
    super.dispose();
  }

  void _changed() {
    final next = _phase;
    if (_shown == next || _finishMotion != null) return;
    if (_shown == DescentPhase.fight &&
        !MediaQuery.disableAnimationsOf(context)) {
      _finishMotion = Timer(combatMotion, () {
        _finishMotion = null;
        if (mounted) setState(() => _shown = _phase);
      });
    } else {
      setState(() => _shown = next);
    }
  }

  Future<void> _inventory(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        '${toolkits[campaign.view.kit]} · ${campaign.view.deck.length} 张牌',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (campaign.view.relics.isNotEmpty) ...[
                Text('遗物', style: display(16, color: jade)),
                for (final id in campaign.view.relics)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${relics[id].name} · ${relics[id].text}'),
                  ),
                const Divider(height: 25),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in campaign.view.deck)
                    SizedBox(
                      width: 126,
                      height: 138,
                      child: CardFace(card: cards[id & 127], id: id),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [ShaftButton('关闭', onPressed: () => Navigator.pop(context))],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: campaign,
    builder: (context, _) {
      final view = campaign.view;
      final drill = campaign.drill;
      final fighting = _shown == DescentPhase.fight;
      final page = switch (_shown) {
        DescentPhase.route => ShaftRoute(
          key: ValueKey((view.sector, view.row)),
          campaign: campaign,
          relics: relics,
        ),
        DescentPhase.fight => DescentFight(
          campaign: campaign,
          cards: cards,
          audio: audio,
        ),
        DescentPhase.draft ||
        DescentPhase.relic ||
        DescentPhase.camp => _StopPage(
          key: ValueKey(_shown),
          campaign: campaign,
          cards: cards,
          relics: relics,
        ),
        DescentPhase.won || DescentPhase.lost =>
          drill == null
              ? _RunEnd(view: view, shift: shift)
              : _DrillEnd(drill: drill, won: _shown == DescentPhase.won),
      };
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (!fighting) ...[
              const Image(
                image: AssetImage(shaftArt),
                fit: BoxFit.cover,
                alignment: Alignment(.4, .1),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xfa101718),
                      Color(0xe4101718),
                      Color(0xb8101718),
                    ],
                    stops: [0, .60, 1],
                  ),
                ),
              ),
            ],
            SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth > 740;
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      wide ? 24 : 10,
                      0,
                      wide ? 24 : 10,
                      6,
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 48,
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: '返回标题',
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.arrow_back, size: 19),
                              ),
                              if (wide)
                                Expanded(
                                  child: Text(
                                    drill != null
                                        ? drill.title
                                        : view.endless
                                        ? '无尽下潜 · ${view.depthLabel}'
                                        : shift == null
                                        ? '隙生 / 裂门之下'
                                        : '每日轮值 · ${shift!.label}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: display(15),
                                  ),
                                )
                              else
                                const Spacer(),
                              if (campaign.saveFailed)
                                IconButton(
                                  tooltip: '存档失败，点击重试',
                                  onPressed: campaign.save,
                                  icon: const Icon(
                                    Icons.save_as_outlined,
                                    color: danger,
                                    size: 20,
                                  ),
                                ),
                              Vitals(view),
                              const SizedBox(width: 7),
                              AudioControl(audio),
                              IconButton(
                                tooltip: '牌组与遗物',
                                onPressed: () => _inventory(context),
                                icon: const Icon(
                                  Icons.style_outlined,
                                  size: 20,
                                ),
                              ),
                              IconButton(
                                tooltip: '玩法手册',
                                onPressed: () => showDescentRules(context),
                                icon: const Icon(Icons.help_outline, size: 20),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        if (fighting && drill != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              drill.goal,
                              style: mono(12, color: lilac),
                            ),
                          ),
                        Expanded(
                          child: SizedBox.expand(
                            key: ValueKey(_shown),
                            child:
                                MediaQuery.disableAnimationsOf(context) ||
                                    fighting
                                ? page
                                : TweenAnimationBuilder<double>(
                                    duration: const Duration(milliseconds: 260),
                                    tween: Tween(begin: 0, end: 1),
                                    curve: Curves.easeOutCubic,
                                    child: page,
                                    builder: (_, value, child) =>
                                        Transform.translate(
                                          offset: Offset(0, 10 * (1 - value)),
                                          child: child,
                                        ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _DrillEnd extends StatelessWidget {
  const _DrillEnd({required this.drill, required this.won});

  final TacticalDrill drill;
  final bool won;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: SingleChildScrollView(
        child: Container(
          decoration: shaftPanel(tint: won ? jade : copper),
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                won ? '达成目标' : '未达成目标',
                style: display(28, color: won ? jade : copper),
              ),
              const SizedBox(height: 10),
              Text(drill.goal),
              const SizedBox(height: 16),
              ShaftButton(
                '再试一次',
                primary: true,
                icon: Icons.replay,
                onPressed: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 5),
              ShaftButton(
                '返回演练',
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StopPage extends StatefulWidget {
  const _StopPage({
    super.key,
    required this.campaign,
    required this.cards,
    required this.relics,
  });
  final Campaign campaign;
  final List<DescentCard> cards;
  final List<DescentRelic> relics;

  @override
  State<_StopPage> createState() => _StopPageState();
}

class _StopPageState extends State<_StopPage> {
  int? _selected;
  DescentView get view => widget.campaign.view;

  @override
  Widget build(BuildContext context) {
    final phase = view.phase;
    final camp = phase == DescentPhase.camp;
    final relic = phase == DescentPhase.relic;
    final full = view.endless && view.deck.length >= endlessDeckLimit;
    final breach = view.endless && view.row == view.sectorRows - 1;
    final ids = camp ? view.deck : view.draft;
    final choice = _selected;
    final id = choice == null || choice >= ids.length ? null : ids[choice];
    final traits = !relic && id != null ? widget.cards[id & 127] : null;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 675;
        return SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 950),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: wide ? 37 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      camp
                          ? '维修台'
                          : relic
                          ? '封存遗物'
                          : breach
                          ? '司闸已击破'
                          : '缴获工具',
                      style: display(wide ? 39 : 27),
                    ),
                    const SizedBox(height: 9),
                    Text(
                      camp
                          ? '在下一段下井之前，只能在这里做一件事。'
                          : relic
                          ? '选一件带走。效果持续到远征结束。'
                          : breach
                          ? '司闸留下了强化卡。进入下一井区时恢复 12 点生命。'
                          : '挑选一张加入牌组，或者带着现有工具继续。',
                      style: const TextStyle(color: nickel, fontSize: 14),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 9,
                      runSpacing: 10,
                      children: [
                        for (final (index, id) in ids.indexed)
                          SizedBox(
                            width: relic
                                ? (wide ? 228 : (box.maxWidth - 10) / 2)
                                : wide
                                ? 139
                                : (box.maxWidth - 18) / 3,
                            height: relic
                                ? 136
                                : wide
                                ? 153
                                : 118,
                            child: relic
                                ? _relic(id, index)
                                : CardFace(
                                    card: widget.cards[id & 127],
                                    id: id,
                                    selected: _selected == index,
                                    onTap: () =>
                                        setState(() => _selected = index),
                                  ),
                          ),
                      ],
                    ),
                    if (traits != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          camp && id! < 128
                              ? '${traits.name} → ${traits.name}+\n${traits.tempered}'
                              : id! >= 128
                              ? traits.tempered
                              : traits.text,
                          style: const TextStyle(color: jade, height: 1.4),
                        ),
                      ),
                    const SizedBox(height: 19),
                    Wrap(
                      spacing: 9,
                      runSpacing: 8,
                      children: [
                        if (camp) ...[
                          ShaftButton(
                            '修整 +${(view.maxHp - view.hp).clamp(0, 12)}',
                            primary: true,
                            icon: Icons.medical_services_outlined,
                            onPressed: view.hp == view.maxHp
                                ? null
                                : () => widget.campaign.apply(
                                    DescentCommand.heal,
                                  ),
                          ),
                          ShaftButton(
                            '强化所选牌',
                            icon: Icons.upgrade,
                            onPressed: id == null || id >= 128
                                ? null
                                : () => widget.campaign.apply(
                                    DescentCommand.temper,
                                    choice!,
                                  ),
                          ),
                          ShaftButton(
                            '移除所选牌',
                            icon: Icons.remove_circle_outline,
                            onPressed: id == null || view.deck.length <= 7
                                ? null
                                : () => _remove(choice!, traits!.name),
                          ),
                        ] else ...[
                          ShaftButton(
                            relic
                                ? '带走遗物'
                                : full
                                ? '替换牌组中的牌'
                                : '加入牌组',
                            primary: true,
                            icon: Icons.add,
                            onPressed: choice == null
                                ? null
                                : !relic && full
                                ? () => _replace(choice)
                                : () => widget.campaign.apply(
                                    relic
                                        ? DescentCommand.relic
                                        : DescentCommand.draft,
                                    choice,
                                  ),
                          ),
                          if (!relic)
                            ShaftButton(
                              '跳过',
                              onPressed: () =>
                                  widget.campaign.apply(DescentCommand.draft),
                            ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _replace(int choice) async {
    final revision = view.revision;
    final slot = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('选择要替换的牌'),
        children: [
          for (final (index, id) in view.deck.indexed)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, index),
              child: Text(
                '${index + 1}  ${widget.cards[id & 127].name}${id >= 128 ? '+' : ''}',
              ),
            ),
        ],
      ),
    );
    if (mounted && slot != null && revision == view.revision) {
      widget.campaign.apply(DescentCommand.draft, choice, slot);
    }
  }

  Widget _relic(int id, int index) => Material(
    color: iron,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(5),
      side: BorderSide(color: _selected == index ? jade : edge),
    ),
    child: InkWell(
      onTap: () => setState(() => _selected = index),
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              [
                Icons.badge_outlined,
                Icons.circle_outlined,
                Icons.science_outlined,
                Icons.battery_charging_full,
                Icons.favorite_border,
                Icons.waves,
              ][id],
              color: jade,
              size: 21,
            ),
            const SizedBox(height: 8),
            Text(widget.relics[id].name, style: display(15)),
            const SizedBox(height: 6),
            Text(
              widget.relics[id].text,
              style: const TextStyle(color: nickel, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );

  void _remove(int index, String name) => unawaited(
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('拆除$name？'),
        content: const Text('这张牌将从本次远征的牌组里移除。'),
        actions: [
          ShaftButton('返回', onPressed: () => Navigator.pop(context)),
          ShaftButton(
            '拆除',
            primary: true,
            onPressed: () {
              Navigator.pop(context);
              widget.campaign.apply(DescentCommand.remove, index);
            },
          ),
        ],
      ),
    ),
  );
}

class _RunEnd extends StatelessWidget {
  const _RunEnd({required this.view, this.shift});
  final DescentView view;
  final DailyShift? shift;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              view.phase == DescentPhase.won
                  ? Icons.lock_open
                  : Icons.report_gmailerrorred_outlined,
              color: view.phase == DescentPhase.won ? jade : danger,
              size: 47,
            ),
            const SizedBox(height: 16),
            if (shift case final daily?) ...[
              Text('每日轮值 · ${daily.label} UTC', style: mono(13, color: copper)),
              const SizedBox(height: 10),
            ],
            Text(
              view.phase == DescentPhase.won ? '井底闸门已开启' : '你倒在井下',
              style: display(34),
            ),
            const SizedBox(height: 14),
            Text(
              '${view.depthLabel}　·　击败 ${view.wins} 组敌人　·　${view.relics.length} 件遗物',
              textAlign: TextAlign.center,
              style: const TextStyle(color: nickel),
            ),
            const SizedBox(height: 8),
            Text(
              '折返 · ${echoInfo(view.echo).$1} × ${view.echoUses}',
              style: mono(13, color: lilac),
            ),
            const SizedBox(height: 21),
            ShaftButton(
              '返回标题',
              primary: true,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    ),
  );
}
