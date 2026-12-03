import 'package:flutter/material.dart';

import '../src/rust/api/descent.dart';
import 'campaign.dart';

const soot = Color(0xff091112);
const iron = Color(0xff152021);
const edge = Color(0xff384a48);
const chalk = Color(0xfffff0d8);
const nickel = Color(0xffb9c9bf);
const jade = Color(0xff91f7d2);
const copper = Color(0xffffc487);
const danger = Color(0xffff907b);
const lilac = Color(0xffc8b3ff);
const cobalt = Color(0xff7fdfff);
const flare = Color(0xffff9bc7);

(String, Color, String) terrainInfo(DescentTerrain terrain) =>
    switch (terrain) {
      DescentTerrain.plain => ('断栈', jade, '地形稳定，可集中布置裂门。'),
      DescentTerrain.furnace => ('熔脉', copper, '敌方行动后，熔脉对停在橙色标记上的敌人造成 4 伤害。'),
      DescentTerrain.current => (
        '逆流',
        cobalt,
        '敌方行动后，蓝色标记把敌人朝入口拉 1 格，也能把敌人送进裂门。',
      ),
      DescentTerrain.crystal => ('鸣晶', lilac, '敌方行动后，紫色标记清除敌人护甲、造成 2 伤害并暴露破绽。'),
    };

const overloadHelp = '主动触发裂门两次后，可引爆两端。爆炸对端点及相邻格的敌人造成 6 伤害，并拆除双门。';

const shaftArt = 'assets/descent/shaft-lit.webp';
const terrainArt = [
  'assets/descent/track-shaft.webp',
  'assets/descent/track-furnace.webp',
  'assets/descent/track-current.webp',
  'assets/descent/track-crystal.webp',
];

String boardArt(DescentView view) =>
    terrainArt[view.endless
        ? view.terrain.index
        : view.row == 3
        ? 1
        : view.row == 6
        ? 3
        : 0];

String foeArt(int kind) => 'assets/descent/foe-$kind.webp';
String cardArt(int id) => switch (id) {
  2 => 'assets/descent/card-hammer.webp',
  14 => 'assets/descent/card-ram.webp',
  16 => 'assets/descent/card-scribe.webp',
  _ => 'assets/expedition/cards/${id.toString().padLeft(2, '0')}.webp',
};

const toolkits = ['裂门工', '闸门卫'];
const kitDescriptions = [
  '用牵索和沉槌调整阵型。抓住射程差，打断关键一击。',
  '封蜡兼顾设门与护甲。用绞盘聚敌，再让闸锤扫过整条线。',
];

(String, IconData, Color, String) echoInfo(DescentEcho echo) => switch (echo) {
  DescentEcho.sweep => ('横波', Icons.waves, lilac, '入口整条线各受 3 伤害。'),
  DescentEcho.break_ => (
    '碎甲',
    Icons.bolt,
    copper,
    '清空目标护甲，造成 4 伤害。对撞时也清空双方护甲。',
  ),
  DescentEcho.ward => (
    '壁垒',
    Icons.shield_outlined,
    jade,
    '目标受 2 伤害，你获得 5 护甲。对撞时也获得护甲。',
  ),
};

BoxDecoration shaftPanel({Color tint = edge}) => BoxDecoration(
  gradient: const LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xff1d2b2b), Color(0xff0d1718)],
  ),
  border: Border.all(color: tint),
  borderRadius: BorderRadius.circular(10),
);

TextStyle display(double size, {Color color = chalk}) => TextStyle(
  fontFamily: 'Georgia',
  fontSize: size,
  color: color,
  fontWeight: FontWeight.w700,
  height: 1.15,
  letterSpacing: .5,
);

TextStyle mono(double size, {Color color = nickel}) => TextStyle(
  fontFamily: 'Consolas',
  fontSize: size,
  color: color,
  fontWeight: FontWeight.w600,
  letterSpacing: .25,
);

class ShaftButton extends StatelessWidget {
  const ShaftButton(
    this.label, {
    super.key,
    this.onPressed,
    this.icon,
    this.primary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: primary ? soot : chalk,
      backgroundColor: primary ? jade : Colors.transparent,
      disabledBackgroundColor: primary ? edge : Colors.transparent,
      disabledForegroundColor: nickel,
      side: BorderSide(
        color: onPressed == null
            ? edge
            : primary
            ? jade
            : edge,
      ),
      minimumSize: const Size(0, 42),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon case final icon?) ...[
          Icon(icon, size: 17),
          const SizedBox(width: 7),
        ],
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class Vitals extends StatelessWidget {
  const Vitals(this.view, {super.key});

  final DescentView view;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.favorite_rounded, size: 17, color: danger),
      const SizedBox(width: 5),
      Text('${view.hp}/${view.maxHp}', style: mono(15, color: chalk)),
      if (view.phase == DescentPhase.fight) ...[
        const SizedBox(width: 13),
        const Icon(Icons.shield_outlined, size: 17, color: jade),
        const SizedBox(width: 4),
        Text('${view.guard}', style: mono(15, color: chalk)),
      ],
    ],
  );
}

class CardFace extends StatelessWidget {
  const CardFace({
    super.key,
    required this.card,
    required this.id,
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.held = false,
    this.available = true,
  });

  final DescentCard card;
  final int id;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool held;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final tint = [jade, copper, const Color(0xffb7d3ee)][card.school];
    final title = '${card.name}${id >= 128 ? '+' : ''}';
    final text = id >= 128 ? card.tempered : card.text;
    return Tooltip(
      message: '$title · ${card.cost} 能量\n$text',
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: iron,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? tint : Color.lerp(edge, tint, .24)!,
            width: selected ? 2 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact =
                    constraints.maxWidth < 126 || constraints.maxHeight < 133;
                return Opacity(
                  opacity: available || selected ? 1 : .62,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Ink.image(
                              image: AssetImage(cardArt(card.art)),
                              fit: BoxFit.cover,
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x17152323),
                                    Colors.transparent,
                                    Color(0xf9060d0f),
                                  ],
                                  stops: [0, .27, 1],
                                ),
                              ),
                            ),
                            Positioned(
                              left: 7,
                              top: 6,
                              child: Container(
                                width: compact ? 20 : 25,
                                height: compact ? 20 : 25,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: RadialGradient(
                                    colors: [iron, soot],
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: tint),
                                ),
                                child: Text(
                                  '${card.cost}',
                                  style: mono(compact ? 12 : 14, color: tint),
                                ),
                              ),
                            ),
                            if (held)
                              const Positioned(
                                right: 6,
                                top: 6,
                                child: Icon(
                                  Icons.bookmark,
                                  size: 18,
                                  color: jade,
                                ),
                              ),
                            Positioned(
                              left: 7,
                              right: 5,
                              bottom: 4,
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: display(compact ? 13 : 17),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!compact)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 3, 7, 6),
                          child: SizedBox(
                            height: 34,
                            child: Text(
                              text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: nickel,
                                fontSize: 11,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ),
                      Container(
                        height: 2,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [tint, tint.withValues(alpha: .20)],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

(String, IconData, Color, String) nodeInfo(DescentNode node) => switch (node) {
  DescentNode.patrol => ('岗哨', Icons.gps_fixed, copper, '清除驻军，然后选一张牌加入牌组。'),
  DescentNode.elite => (
    '警戒区',
    Icons.warning_amber_rounded,
    danger,
    '遭遇更强的敌阵。获胜后获得卡牌和一件遗物。',
  ),
  DescentNode.vault => (
    '封存库',
    Icons.diamond_outlined,
    jade,
    '打开封存柜，在三件遗物中选一件带走。',
  ),
  DescentNode.camp => (
    '维修台',
    Icons.handyman_outlined,
    const Color(0xffb6cde9),
    '恢复 12 生命、强化一张牌，或从牌组移除一张牌。',
  ),
  DescentNode.warden => (
    '井底闸门',
    Icons.lock_outline,
    danger,
    '击溃无面督工和它的护卫，控制井底闸门。',
  ),
};

Future<void> showDescentRules(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('裂门工手册'),
    content: const SizedBox(
      width: 490,
      child: SingleChildScrollView(
        child: Text(
          '裂门两端必须刻在空格上。刻第三端时，最早的端点消失。敌人被推入、拉入或自行走入任一端，都会传到另一端并受到伤害。出口有敌人时，双方碰撞。你主动触发的第一道裂门每回合返还 1 能量。\n\n'
          '你主动送进裂门的第一名存活敌人会留下折返印记。花 1 能量把它拉回当时的入口，触发出发前选择的模组。若落点已被占据，双方各受 4 点伤害。每轮可折返一次，标记在回合结束时消失。\n\n'
          '把近战推远或把炮手推出射程，可以让已经预告的攻击落空。格子上方显示敌方行动。行动按靠近入口到远离入口的顺序结算，同一排按左到右。第四层炉口在敌方行动后喷发。第 7 回合起，矿压每轮上升。\n\n'
          '回合开始获得 3 能量并补至 5 张手牌。结束回合时可保留 1 张牌，护甲在下一回合开始时清空。\n\n'
          '无尽下潜每五层遇到一位司闸。击败司闸可取得强化卡，并修复 12 点生命后继续下潜。每场战斗都能为裂门过载蓄能。$overloadHelp\n\n'
          '鼠标停在可用目标上可预演，点击目标出牌。触屏先点格子预演，再点一次出牌。1–8 选牌，左右方向键选目标，Enter 确认，E 预演折返，R 保留，空格结束回合，Esc 取消选择。',
        ),
      ),
    ),
    actions: [ShaftButton('关闭', onPressed: () => Navigator.pop(context))],
  ),
);
