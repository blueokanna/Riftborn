import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../render/fold_atlas.dart';
import '../src/rust/api/duel.dart';
import 'print_images.g.dart';

const night = Color(0xff101321);
const panel = Color(0xff1c2134);
const edge = Color(0xff343b51);
const parchment = Color(0xfff8edcf);
const brass = Color(0xffe8ce8b);
const dim = Color(0xffb5b9cc);
const teal = Color(0xff9ce3cc);
const coral = Color(0xffff9b8c);

const printColors = [
  coral,
  Color(0xffffb55f),
  Color(0xfffa7e70),
  teal,
  Color(0xff8bcef4),
  Color(0xff85e6db),
  Color(0xffc69af5),
  Color(0xffdcaff9),
  Color(0xffd1f7a5),
  Color(0xffffbc60),
  Color(0xfffe8c7e),
  Color(0xffef7b8f),
  Color(0xffb4ecbf),
  Color(0xff88dae8),
  Color(0xfff6d883),
  Color(0xffcb99f3),
  Color(0xffdbb0f1),
  Color(0xffd1a9fd),
];

const deckNames = ['破拍', '镜守', '织隙'];
const deckNotes = [
  '裂痕接连击。抓住空挡打穿护盾。',
  '叠盾保命，以反照逼对方改变出牌顺序。',
  '靠零费牌留隙，积攒蓄力再打出重击。',
];
const deckCovers = [0, 5, 16];

Future<FoldAtlas?> bakeFoil() => FoldAtlas.bakeArtwork([
  for (var i = 0; i < printColors.length; i++)
    [
      (const Offset(-2, 0), Offset(-.35, -1.1 + (i % 3) * .23)),
      (const Offset(.35, .9), Offset(2, -.25 + (i ~/ 3) * .09)),
      if (i.isOdd) (const Offset(-.28, .58), const Offset(.44, -.71)),
    ],
], printColors);

final riftbornMark = MemoryImage(base64Decode(encodedMark));
final _printImages = <int, MemoryImage>{};

class PrintArt extends StatelessWidget {
  const PrintArt(this.id, {super.key});
  final int id;
  MemoryImage get image => _printImages.putIfAbsent(
    id,
    () => MemoryImage(base64Decode(encodedPrints[id])),
  );

  @override
  Widget build(BuildContext context) => Image(
    image: image,
    fit: BoxFit.cover,
    excludeFromSemantics: true,
    filterQuality: FilterQuality.low,
  );
}

class CardFace extends StatelessWidget {
  const CardFace({
    super.key,
    required this.id,
    required this.card,
    this.compact = false,
    this.selected = false,
    this.artAspectRatio,
    this.assigned,
    this.onTap,
    this.onDetail,
  });
  final int id;
  final CardPrint card;
  final bool compact, selected;
  final double? artAspectRatio;
  final int? assigned;
  final VoidCallback? onTap, onDetail;

  @override
  Widget build(BuildContext context) {
    final pigment = printColors[id];
    return Semantics(
      selected: selected,
      label:
          '${card.name}，${card.cost} 点能量。出牌：${card.main}。隙效：${card.link}。${assigned == null ? '' : '已排在第 $assigned 拍。'}',
      child: Material(
        clipBehavior: Clip.antiAlias,
        color: panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? brass : edge,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: artAspectRatio ?? (compact ? 1.13 : 1.32),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PrintArt(id),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _Counter('${card.cost}', pigment),
                    ),
                    if (assigned case final beat?)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: _Counter('$beat拍', teal),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 4 : 12,
                  7,
                  compact ? 4 : 12,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: compact
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: parchment,
                        fontWeight: FontWeight.w800,
                        fontSize: compact ? 13 : 19,
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 5),
                      Text(
                        card.main,
                        style: const TextStyle(
                          color: parchment,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '隙效 · ${card.link}',
                        style: TextStyle(
                          color: pigment,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ],
                    if (onDetail != null)
                      InkWell(
                        onTap: onDetail,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: 5,
                            horizontal: 5,
                          ),
                          child: Icon(
                            Icons.info_outline_rounded,
                            color: dim,
                            size: 17,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: night,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class FoilStamp extends CustomPainter {
  FoilStamp(this.atlas, this.id);
  final FoldAtlas atlas;
  final int id;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    atlas.image,
    atlas.source(id),
    Offset.zero & size,
    Paint()..filterQuality = ui.FilterQuality.medium,
  );

  @override
  bool shouldRepaint(FoilStamp oldDelegate) =>
      oldDelegate.atlas != atlas || oldDelegate.id != id;
}
