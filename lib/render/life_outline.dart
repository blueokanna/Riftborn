import 'dart:ui';

import '../src/rust/api/game.dart' as rules;

/// The same occupied cells drive the living membrane and the collected print.
class LifeOutline {
  LifeOutline(rules.Life life, int side) {
    final cells = {
      for (final n in life.cells)
        Offset((n % side).toDouble(), (n ~/ side).toDouble()),
    };
    final mean = cells.reduce((a, b) => a + b) / cells.length.toDouble();
    final nearest = cells.reduce(
      (a, b) =>
          (a - mean).distanceSquared <= (b - mean).distanceSquared ? a : b,
    );
    for (final p in cells) {
      final rect = p & const Size(1, 1);
      footprint.addRect(rect);
      final top = !cells.contains(p - const Offset(0, 1)),
          bottom = !cells.contains(p + const Offset(0, 1));
      final left = !cells.contains(p - const Offset(1, 0)),
          right = !cells.contains(p + const Offset(1, 0));
      const round = Radius.circular(.46);
      final part = Path()
        ..addRRect(
          RRect.fromRectAndCorners(
            rect,
            topLeft: top && left ? round : Radius.zero,
            topRight: top && right ? round : Radius.zero,
            bottomLeft: bottom && left ? round : Radius.zero,
            bottomRight: bottom && right ? round : Radius.zero,
          ),
        );
      membrane = Path.combine(PathOperation.union, membrane, part);
    }
    bounds = membrane.getBounds();
    final middle = mean + const Offset(.5, .5);
    center = membrane.contains(middle)
        ? middle
        : nearest + const Offset(.5, .5);
  }
  final footprint = Path();
  Path membrane = Path();
  late final Rect bounds;
  late final Offset center;
}
