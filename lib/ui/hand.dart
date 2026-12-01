import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game/session.dart';
import '../game/visuals.dart';
import '../render/fold_atlas.dart';
import '../src/rust/api/game.dart' as r;

class Hand extends StatelessWidget {
  const Hand({
    super.key,
    required this.game,
    required this.atlas,
    required this.drag,
    required this.tall,
  });
  final Session game;
  final FoldAtlas? atlas;
  final ValueChanged<Offset> drag;
  final bool tall;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < game.table.hand.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: _card(context, i)),
      ],
    ],
  );
  Widget _card(BuildContext context, int i) {
    final shape = game.table.hand[i],
        color = pigments[shape],
        selected = game.draft?.verb == r.Verb.place && game.draft?.card == i;
    final artwork = atlas == null
        ? CustomPaint(painter: SpecimenPainter(game.catalog[shape], color))
        : CustomPaint(painter: _Tile(atlas!, shape));
    return Semantics(
      button: true,
      selected: selected,
      label: '手牌 ${i + 1}，${names[shape]}，${materials[shape]}',
      child: GestureDetector(
        onPanStart: (d) {
          game.selectHand(i);
          drag(d.globalPosition);
        },
        onPanUpdate: (d) => drag(d.globalPosition),
        child: Container(
          decoration: BoxDecoration(
            color: Color.lerp(paper, color, selected ? .31 : .16),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(selected ? 28 : 18),
              topRight: const Radius.circular(18),
              bottomRight: Radius.circular(selected ? 28 : 18),
              bottomLeft: const Radius.circular(18),
            ),
            border: Border.all(
              color: selected ? forest : color.withValues(alpha: .32),
              width: selected ? 2 : 1,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => game.selectHand(i),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: tall ? 12 : 7,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: tall ? 73 : 43,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          artwork,
                          if (selected)
                            const Align(
                              alignment: Alignment.topRight,
                              child: Icon(
                                Icons.check_circle,
                                size: 15,
                                color: forest,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      names[shape],
                      style: const TextStyle(
                        color: ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                      ),
                    ),
                    if (tall)
                      Text(
                        materials[shape],
                        style: const TextStyle(color: muted, fontSize: 11),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tile extends CustomPainter {
  _Tile(this.atlas, this.shape);
  final FoldAtlas atlas;
  final int shape;
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    canvas.drawImageRect(
      atlas.image,
      atlas.source(shape),
      Rect.fromCenter(
        center: size.center(Offset.zero),
        width: side,
        height: side,
      ),
      Paint()..filterQuality = ui.FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_Tile old) => atlas != old.atlas || shape != old.shape;
}
