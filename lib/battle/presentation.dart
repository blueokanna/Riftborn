import 'package:flutter/material.dart';

import '../duel/prints.dart' show FoilStamp, PrintArt;
import '../render/fold_atlas.dart';
import '../src/rust/api/battle.dart';

const ink = Color(0xff100f19);
const ivory = Color(0xffffeed7);
const fog = Color(0xffbfb4c9);
const slate = Color(0xff201b2c);
const border = Color(0xff493d52);
const moss = Color(0xffbcecd8);
const ember = Color(0xffffab8d);

class BattleArt extends StatelessWidget {
  const BattleArt(this.id, {super.key});

  final int id;
  static AssetImage imageFor(int id) => AssetImage(
    'assets/expedition/cards/${id.toString().padLeft(2, '0')}.webp',
  );

  @override
  Widget build(BuildContext context) => Image(
    image: imageFor(id),
    fit: BoxFit.cover,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => PrintArt(id),
  );
}

class ArenaArt extends StatelessWidget {
  const ArenaArt({super.key, this.stage = 0, this.hero = false});

  final int stage;
  final bool hero;

  @override
  Widget build(BuildContext context) => Image.asset(
    hero
        ? 'assets/expedition/citadel.webp'
        : 'assets/expedition/arena-$stage.webp',
    fit: BoxFit.cover,
    alignment: hero ? Alignment.centerRight : Alignment.center,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const ColoredBox(color: slate),
  );
}

Future<void> showBattleRules(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('怎样打出伤害？'),
    content: const SizedBox(
      width: 390,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('你的回合有 3 点能量。选一张牌，查看结果，再出牌。结束回合时弃掉没打的牌。键盘可按 1–5 选牌，按回车确认。'),
            SizedBox(height: 14),
            Text('花 1 点能量把金色折点放到空刻度上。撞中时造成 3 点伤害，剩余推力每格再加 1 点，然后裂纹通常弹回出发格。'),
            SizedBox(height: 14),
            Text(
              '折点破碎后留下蓝色回响。任意一方推过它都能造成 3 点伤害，裂纹继续前进。每回合可借回响回收 1 点能量。旧焦痕上暂时不能设折点。',
            ),
            SizedBox(height: 14),
            Text('玩一条连击路线：先撞折点，再把新折点设在回响后面。一次推进可以先引爆蓝色回响，再撞到金色折点。'),
            SizedBox(height: 14),
            Text('撞壁会打出 2 至 5 点伤害，裂纹弹回中央。锚定抵消推力，护盾抵挡伤害，两者在持有者下次回合开始时清空。'),
          ],
        ),
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('开始出牌'),
      ),
    ],
  ),
);

class ImageCard extends StatelessWidget {
  const ImageCard({
    super.key,
    required this.id,
    required this.card,
    this.selected = false,
    this.available = true,
    this.compact = false,
    this.onTap,
    this.onDetail,
  });
  final int id;
  final BattleCard card;
  final bool selected, available, compact;
  final VoidCallback? onTap, onDetail;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    selected: selected,
    label: '${card.name}，${card.cost} 能量，${card.text}',
    onTap: onTap,
    onLongPress: onDetail,
    child: ExcludeSemantics(
      child: Material(
        color: slate,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(
            color: selected ? moss : border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          onLongPress: onDetail,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    BattleArt(id),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [.55, 1],
                          colors: [Colors.transparent, Color(0xb711151a)],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 5,
                      left: 5,
                      child: CircleAvatar(
                        radius: compact ? 9 : 13,
                        backgroundColor: available ? moss : border,
                        foregroundColor: available ? ink : fog,
                        child: Text(
                          '${card.cost}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: compact ? 11 : 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: compact
                    ? const EdgeInsets.all(3)
                    : const EdgeInsets.fromLTRB(9, 5, 9, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 13 : 16,
                        fontWeight: FontWeight.w800,
                        color: ivory,
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 2),
                      Text(
                        card.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.24,
                          color: fog,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> cardDetail(
  BuildContext context,
  BattleCard card,
  int id,
  Future<FoldAtlas?> Function() loadAtlas,
) {
  final artwork = loadAtlas();
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(card.name),
      content: SizedBox(
        width: 280,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(aspectRatio: 1, child: BattleArt(id)),
              ),
              FutureBuilder(
                future: artwork,
                builder: (context, snapshot) => switch (snapshot.data) {
                  final FoldAtlas atlas => SizedBox(
                    height: 48,
                    width: 48,
                    child: CustomPaint(painter: FoilStamp(atlas, id)),
                  ),
                  null => const SizedBox.shrink(),
                },
              ),
              const SizedBox(height: 8),
              Text(
                '${card.cost} 点能量 · ${card.text}',
                style: const TextStyle(fontSize: 16),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}
