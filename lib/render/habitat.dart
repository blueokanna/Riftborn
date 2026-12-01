import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game/session.dart';
import '../game/visuals.dart';
import '../src/rust/api/game.dart' as r;
import 'aurora_motion.dart';
import 'life_outline.dart';

class FieldSpace {
  FieldSpace(Size size, int side)
    : step = math.min(size.width - 34, size.height - 32) / (side + 0.5),
      center = size.center(Offset.zero),
      half = side / 2;
  final double step, half;
  final Offset center;
  Offset get origin => center - Offset(half, half) * step;
  Offset grid(Offset point) => (point - origin) / step;
}

class Habitat extends StatefulWidget {
  const Habitat({
    super.key,
    required this.session,
    required this.motion,
    required this.scorePosition,
  });
  final Offset? Function(int player) scorePosition;
  final Session session;
  final AuroraMotion motion;
  @override
  State<Habitat> createState() => HabitatState();
}

class HabitatState extends State<Habitat> {
  Session get game => widget.session;
  late r.Table table;
  r.Move? _previous;
  Offset _from = Offset.zero, _to = Offset.zero, _grab = Offset.zero;
  double _snapAt = -1, _turnAt = -2;
  Offset? _gap;
  Offset? _harvestTarget;
  ui.Picture? _pieces;
  int? _hidden;
  Map<int, _Body> _bodies = {};
  List<_Body> _born = [], _lost = [], _caught = [];
  double _angleFrom = 0, _angleTo = 0;
  double get _angle => ui.lerpDouble(
    _angleFrom,
    _angleTo,
    Curves.easeOutCubic.transform(_progress(_snapAt, .15)),
  )!;
  @override
  void initState() {
    super.initState();
    table = game.table;
    game.addListener(_sync);
    _sync(initial: true);
  }

  @override
  void dispose() {
    game.removeListener(_sync);
    _pieces?.dispose();
    super.dispose();
  }

  double _progress(double start, double duration) => widget.motion.reduced
      ? 1
      : ((widget.motion.now - start) / duration).clamp(0, 1);
  Offset get _anchor => Offset.lerp(
    _from,
    _to,
    Curves.easeOutCubic.transform(_progress(_snapAt, .15)),
  )!;
  void _sync({bool initial = false}) {
    final m = game.draft;
    final changed = table != game.table;
    final hidden = m?.verb == r.Verb.shift ? m?.card : null;
    if (changed || initial) {
      final moved = game.lastMove;
      final oldPiece = moved?.verb == r.Verb.shift
          ? table.pieces.where((p) => p.id == moved!.card).firstOrNull
          : null;
      _gap = oldPiece == null
          ? null
          : Offset(oldPiece.x.toDouble(), oldPiece.y.toDouble());
      table = game.table;
      _turnAt = changed ? widget.motion.now : -2;
      final delta = game.lastTurn;
      if (changed && delta != null && delta.harvest.isNotEmpty) {
        final target = widget.scorePosition(delta.harvest.first.owner);
        final box = context.findRenderObject() as RenderBox?;
        _harvestTarget = target == null || box == null || !box.hasSize
            ? null
            : space.grid(box.globalToLocal(target));
      }
      _lost = [
        for (final l in delta?.losses ?? <r.Life>[])
          _bodies[l.id] ?? _Body(l, table.side),
      ];
      _caught = [
        for (final l in delta?.harvest ?? <r.Life>[])
          _bodies[l.id] ?? _Body(l, table.side),
      ];
      _bodies = {
        for (final l in table.regions)
          l.id: _bodies[l.id]?.life.shell == l.shell
              ? _bodies[l.id]!
              : _Body(l, table.side),
      };
    }
    if (changed || initial || hidden != _hidden) {
      _hidden = hidden;
      _pieces?.dispose();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      for (final p in table.pieces) {
        if (p.id == hidden) continue;
        _drawPiece(
          canvas,
          game,
          p.shape,
          Offset(p.x.toDouble(), p.y.toDouble()),
          p.rotation,
          _pieceColor(p),
          fixed: p.fixed,
        );
      }
      _pieces = recorder.endRecording();
    }
    if (m != null && m.verb != r.Verb.gather && m != _previous) {
      final dest = Offset(m.x.toDouble(), m.y.toDouble());
      final same = _previous?.verb == m.verb && _previous?.card == m.card;
      _from = same ? _anchor : dest;
      _angleFrom = same ? _angle : m.rotation.toDouble();
      _angleTo = _angleFrom + (m.rotation - _angleFrom + 2) % 4 - 2;
      _to = dest;
      _snapAt = widget.motion.now;
    }
    _previous = m;
    _born = [
      for (final l in game.forecast?.births ?? <r.Life>[]) _Body(l, table.side),
    ];
    if (!initial) {
      widget.motion.transition(changed ? .88 : .19);
      setState(() {});
    }
  }

  FieldSpace get space =>
      FieldSpace((context.findRenderObject()! as RenderBox).size, table.side);
  void fromHand(Offset global) {
    final box = context.findRenderObject()! as RenderBox;
    final local = box.globalToLocal(global);
    if (!(Offset.zero & box.size).contains(local)) return;
    final point = space.grid(local);
    game.position(x: point.dx.round(), y: point.dy.round());
  }

  r.Piece? _hit(Offset grid) {
    r.Piece? hit;
    var best = .38;
    for (final p in table.pieces.reversed) {
      final q = rotatePoint(
        grid - Offset(p.x.toDouble(), p.y.toDouble()),
        4 - p.rotation,
      );
      for (final (a, b) in linesOf(game.catalog[p.shape])) {
        final d = b - a;
        final t = (((q - a).dx * d.dx + (q - a).dy * d.dy) / d.distanceSquared)
            .clamp(0.0, 1.0);
        final dist = (q - a - d * t).distance;
        if (dist < best) {
          best = dist;
          hit = p;
        }
      }
    }
    return hit;
  }

  void _start(Offset local, {required bool tap}) {
    if (game.finished) return;
    final q = space.grid(local), p = _hit(q), draft = game.draft;
    if (draft == null || draft.verb == r.Verb.gather) {
      if (p != null) {
        game.selectPiece(p);
        _grab = q - Offset(p.x.toDouble(), p.y.toDouble());
      } else {
        _grab = Offset.zero;
      }
    } else {
      final anchor = Offset(draft.x.toDouble(), draft.y.toDouble());
      final shape = draft.verb == r.Verb.place
          ? table.hand[draft.card]
          : table.pieces.firstWhere((p) => p.id == draft.card).shape;
      final local = rotatePoint(q - anchor, 4 - draft.rotation);
      final onDraft = linesOf(game.catalog[shape]).any((l) {
        final d = l.$2 - l.$1, v = local - l.$1;
        return (v -
                    d *
                        ((v.dx * d.dx + v.dy * d.dy) / d.distanceSquared).clamp(
                          0,
                          1,
                        ))
                .distance <
            .45;
      });
      _grab = !tap && onDraft ? q - anchor : Offset.zero;
      if (!onDraft || tap) {
        game.position(x: (q - _grab).dx.round(), y: (q - _grab).dy.round());
      }
    }
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(28),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => _start(d.localPosition, tap: true),
      onPanStart: (d) => _start(d.localPosition, tap: false),
      onPanUpdate: (d) {
        final q = space.grid(d.localPosition) - _grab;
        game.position(x: q.dx.round(), y: q.dy.round());
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: CustomPaint(painter: _Ground(table.side))),
          RepaintBoundary(
            child: CustomPaint(painter: _Water(this, widget.motion)),
          ),
        ],
      ),
    ),
  );
}

Color _pieceColor(r.Piece p) => p.id == 1
    ? const Color(0xffe7aa81)
    : p.id == 2
    ? const Color(0xff8bd6c4)
    : Color.lerp(pigments[p.shape], Colors.white, .36)!;
void _drawPiece(
  Canvas c,
  Session game,
  int shape,
  Offset pos,
  num rot,
  Color color, {
  bool fixed = false,
}) {
  c.save();
  c.translate(pos.dx, pos.dy);
  c.rotate(rot * math.pi / 2);
  final lines = linesOf(game.catalog[shape]);
  for (final (a, b) in lines) {
    ribbon(c, a, b, color, .21, pins: false);
  }
  final nodes = {
    for (final (a, b) in lines) ...[a, b],
  };
  for (final p in nodes) {
    c.drawCircle(p, .084, Paint()..color = forest);
    c.drawCircle(
      p,
      .046,
      Paint()..color = Color.lerp(color, Colors.white, .65)!,
    );
  }
  if (fixed) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: .21, height: .21),
        const Radius.circular(.045),
      ),
      Paint()..color = paper,
    );
    c.drawCircle(Offset.zero, .041, Paint()..color = forest);
  }
  c.restore();
}

class _Ground extends CustomPainter {
  _Ground(this.side);
  final int side;
  @override
  void paint(Canvas c, Size size) {
    final rect = Offset.zero & size;
    c.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.15, -.25),
          radius: 1,
          colors: [Color(0xff285a49), Color(0xff10392f), Color(0xff0c302a)],
        ).createShader(rect),
    );
    // Contour lines stay outside the strongest contrast range of playable edges.
    final contour = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = const Color(0x197cc89a);
    for (final origin in [
      Offset(size.width * .05, size.height * .97),
      Offset(size.width * .97, -size.height * .04),
    ]) {
      for (var i = 1; i <= 16; i++) {
        final r = size.shortestSide * (.045 + i * .024);
        final path = Path();
        for (var k = 0; k <= 96; k++) {
          final t = k * math.pi / 48;
          final wave =
              1 + .1 * math.sin(t * 3 + i * .08) + .055 * math.cos(t * 5);
          final p =
              origin + Offset(math.cos(t) * 1.31, math.sin(t) * .78) * r * wave;
          if (k == 0) {
            path.moveTo(p.dx, p.dy);
          } else {
            path.lineTo(p.dx, p.dy);
          }
        }
        c.drawPath(path, contour);
      }
    }
    final field = FieldSpace(size, side);
    c.translate(field.origin.dx, field.origin.dy);
    c.scale(field.step);
    final dots = Paint()..color = const Color(0x719cbfa6);
    for (var y = 0; y <= side; y++) {
      for (var x = 0; x <= side; x++) {
        final p = Offset(x.toDouble(), y.toDouble());
        c.drawCircle(p, .023, dots);
        if (x % 4 == 0 && y % 4 == 0) {
          c.drawLine(
            p - const Offset(.075, 0),
            p + const Offset(.075, 0),
            dots..strokeWidth = .014,
          );
          c.drawLine(
            p - const Offset(0, .075),
            p + const Offset(0, .075),
            dots,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Ground old) => side != old.side;
}

class _Body extends LifeOutline {
  _Body(this.life, int side) : super(life, side) {
    final pigment = owners[life.owner];
    dye = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(pigment, Colors.white, .46)!,
        pigment,
        Color.lerp(pigment, forest, .64)!,
      ],
    ).createShader(bounds);
  }
  final r.Life life;
  late final ui.Shader dye;
  void paint(
    Canvas c,
    double time, {
    double alpha = 1,
    bool ghost = false,
    bool mature = false,
    bool loss = false,
  }) {
    if (alpha <= .001) return;
    final shell = life.shell,
        color = loss ? const Color(0xffff967e) : owners[life.owner];
    final pulse = math.sin(time * 1.8 + life.id);
    c.drawPath(
      footprint,
      Paint()
        ..color = color.withValues(
          alpha:
              alpha *
              (shell
                  ? .06
                  : ghost
                  ? .19
                  : .29 + .025 * pulse),
        ),
    );
    if (shell) {
      c.drawCircle(
        center,
        .12,
        Paint()
          ..color = color.withValues(alpha: .42 * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .018,
      );
      return;
    }
    c.save();
    c.clipPath(footprint);
    c.save();
    c.translate(center.dx, center.dy + .032 * pulse);
    c.scale(.80 + .015 * pulse, .80 - .014 * pulse);
    c.translate(-center.dx, -center.dy);
    c.drawPath(
      membrane,
      Paint()
        ..shader = dye
        ..color = Colors.white.withValues(alpha: alpha * (ghost ? .62 : .91)),
    );
    c.drawPath(
      membrane,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .023
        ..color = color.withValues(alpha: alpha * .8),
    );
    c.restore();
    c.translate(center.dx, center.dy + .04 * pulse);
    c.scale(1 + .024 * pulse, 1 - .022 * pulse);
    final fin = Paint()
      ..color = Colors.white.withValues(alpha: .34 * alpha)
      ..strokeWidth = .022
      ..style = PaintingStyle.stroke;
    for (final sign in [-1.0, 1.0]) {
      final curve = Path()
        ..moveTo(sign * .18, .17)
        ..quadraticBezierTo(sign * .34, .32 + pulse * .023, sign * .49, .19);
      c.drawPath(curve, fin);
    }
    final eye = Paint()..color = forest.withValues(alpha: alpha);
    final blink = (time + life.id * .37) % 4.7 < .12;
    for (final x in [-.105, .105]) {
      c.drawOval(
        Rect.fromCenter(
          center: Offset(x, -.02),
          width: .069,
          height: blink ? .023 : .105,
        ),
        eye,
      );
    }
    final mark = Paint()
      ..style = mature ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = .023
      ..color = forest.withValues(alpha: alpha * .85);
    for (var i = 0; i < life.points; i++) {
      c.drawCircle(Offset((i - (life.points - 1) / 2) * .16, .21), .045, mark);
    }
    c.restore();
  }
}

class _Water extends CustomPainter {
  _Water(this.scene, AuroraMotion clock) : super(repaint: clock);
  final HabitatState scene;
  @override
  void paint(Canvas c, Size size) {
    final game = scene.game, t = scene.table, clock = scene.widget.motion;
    final field = FieldSpace(size, t.side);
    c.translate(field.origin.dx, field.origin.dy);
    c.scale(field.step);
    final phase = scene._progress(scene._turnAt, .85),
        now = clock.reduced ? 1.0 : clock.now;
    final delta = game.lastTurn, preview = game.forecast;
    for (final b in scene._bodies.values) {
      final l = b.life;
      final fresh = delta?.births.any((v) => v.id == l.id) ?? false;
      final losing = preview?.losses.any((v) => v.id == l.id) ?? false;
      b.paint(
        c,
        now,
        alpha: fresh ? Curves.easeOut.transform(phase) : 1,
        loss: losing,
        mature: t.turn >= l.born + 2,
      );
    }
    for (final b in scene._born) {
      b.paint(c, now, ghost: true);
    }
    if (phase < 1) {
      for (final b in [...scene._lost, ...scene._caught]) {
        final harvest = scene._caught.contains(b);
        final m = game.lastMove;
        final previous = scene._gap;
        final target = harvest
            ? scene._harvestTarget ?? Offset(t.side - .1, -.55)
            : previous ??
                  Offset((m?.x ?? 4).toDouble(), (m?.y ?? 4).toDouble());
        final u = Curves.easeInOutCubic.transform(phase);
        final travel =
            (target - b.center) * u + Offset(0, -math.sin(math.pi * u) * .32);
        c.save();
        c.translate(b.center.dx + travel.dx, b.center.dy + travel.dy);
        c.scale(1 - .84 * u, 1 - .95 * u);
        c.translate(-b.center.dx, -b.center.dy);
        b.paint(c, now, alpha: 1 - u);
        c.restore();
      }
    }
    c.drawPicture(scene._pieces!);
    final m = game.draft;
    if (m != null && m.verb != r.Verb.gather) {
      final shape = m.verb == r.Verb.place
          ? t.hand[m.card]
          : t.pieces.firstWhere((p) => p.id == m.card).shape;
      final valid = preview?.rule == r.Rule.legal;
      final color = valid ? owners[game.player] : const Color(0xffff9983);
      final anchor = scene._anchor;
      c.drawCircle(
        anchor,
        .2,
        Paint()
          ..color = color.withValues(alpha: .6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .027,
      );
      _drawPiece(c, game, shape, anchor, scene._angle, color);
    }
  }

  @override
  bool shouldRepaint(_Water old) => true;
}
