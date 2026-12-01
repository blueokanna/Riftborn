import 'package:flutter/material.dart';

import '../render/fold_atlas.dart';
import '../src/rust/api/duel.dart';
import 'prints.dart';

Future<void> showPrint(
  BuildContext context,
  List<CardPrint> cards,
  int id,
  FoldAtlas? foil,
) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    backgroundColor: panel,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(15),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CardFace(id: id, card: cards[id]),
            if (foil != null)
              SizedBox(
                height: 66,
                width: 66,
                child: CustomPaint(painter: FoilStamp(foil, id)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭牌面'),
            ),
          ],
        ),
      ),
    ),
  ),
);

Future<void> showRules(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('留隙与出牌'),
    content: const SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('每轮抽 5 张牌，用 3 点能量在五拍中排牌。每拍最多一张牌。同拍撞牌时，优先方先出，优先方每轮轮换。'),
          SizedBox(height: 12),
          Text(
            '假设第一拍排摆钟、第三拍排断弦，第二拍留空。如果敌人在第二拍出牌，摆钟先压低敌方下次伤害，断弦随后反击。第三拍的断弦还是会正常出牌。',
          ),
          SizedBox(height: 12),
          Text(
            '护盾抵挡伤害。蓄力加到己方下一次伤害上，裂痕加到目标受到的下一次伤害上。反照在受到下一次正伤害时回敬对方，即使护盾挡住了伤害。状态保留到本轮结束。',
          ),
          SizedBox(height: 12),
          Text(
            '每拍完成后检定胜负。同拍耗尽生命为平局。18 轮后以剩余生命比例判胜。单人共四场，获胜后可换一张牌并回 6 生命，或者休整回 12 生命。',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('回到游戏'),
      ),
    ],
  ),
);

Future<void> showCatalog(
  BuildContext context,
  List<CardPrint> cards,
  FoldAtlas? foil,
) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 750, maxHeight: 660),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '牌谱',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: '关闭牌谱',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) => GridView.builder(
                  itemCount: cards.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: bounds.maxWidth < 430 ? 3 : 5,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: .75,
                  ),
                  itemBuilder: (context, i) => CardFace(
                    id: i,
                    card: cards[i],
                    compact: true,
                    onTap: () => showPrint(context, cards, i, foil),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);
