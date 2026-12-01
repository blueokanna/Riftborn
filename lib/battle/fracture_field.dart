import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../src/rust/api/battle.dart';
import 'match.dart';
import 'presentation.dart';

const foldGold = Color(0xfff3ca78);
const echoBlue = Color(0xff89dcff);
const castEnd = .23;
const impactAt = .59;
const recoilEnd = .89;

double foldChangeAt(BattleView next) =>
    next.strike > 0 && next.tip.abs() != 12 ? impactAt : castEnd;

double echoAt(BattleView before, BattleView after) {
  if (after.echoTip == noPosition) return impactAt;
  final distance = (after.tip - before.pressure).abs();
  if (distance == 0) return impactAt;
  final progress = (after.echoTip - before.pressure).abs() / distance;
  return castEnd + (impactAt - castEnd) * math.sqrt(progress.clamp(0.0, 1.0));
}

int visibleEcho(BattleView before, BattleView after, double time) {
  if (after.echoStrike > 0) {
    if (time < echoAt(before, after)) {
      return before.echo ? before.scar : noPosition;
    }
    if (time < impactAt) return noPosition;
  }
  final state = time < foldChangeAt(after) ? before : after;
  return state.echo ? state.scar : noPosition;
}

double phase(
  double time,
  double start,
  double end, [
  Curve curve = Curves.linear,
]) => curve.transform(((time - start) / (end - start)).clamp(0.0, 1.0));

Offset trackPoint(Size size, num position, bool reverse) => Offset(
  size.width * (.5 + position * (reverse ? -.86 : .86) / 24),
  size.height * .64,
);

class TrackBed extends CustomPainter {
  const TrackBed({required this.stage});

  final int stage;

  static const _metal = [foldGold, echoBlue, ember, Color(0xffc0abfa)];

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0, .32, .61, 1],
        colors: [
          Color(0x0b100f19),
          Color(0x14100f19),
          Color(0x93100f19),
          Color(0xc8100f19),
        ],
      ).createShader(bounds);
    canvas.drawRect(bounds, paint);
    paint.shader = null;
    final left = trackPoint(size, -12, false);
    final right = trackPoint(size, 12, false);
    final trim = _metal[stage];
    final rail = RRect.fromRectAndRadius(
      Rect.fromLTRB(left.dx - 7, left.dy - 15, right.dx + 7, right.dy + 15),
      const Radius.circular(5),
    );
    paint.color = const Color(0xdd100f19);
    canvas.drawRRect(rail, paint);
    paint
      ..style = PaintingStyle.stroke
      ..color = trim.withValues(alpha: .37)
      ..strokeWidth = 1;
    canvas.drawRRect(rail, paint);
    paint
      ..color = trim.withValues(alpha: .19)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(left, right, paint);
    paint
      ..strokeWidth = 1
      ..color = trim.withValues(alpha: .54);
    canvas.drawLine(left, right, paint);
    for (var step = -12; step <= 12; step++) {
      final point = trackPoint(size, step, false);
      final end = step.abs() == 12;
      final socket = !end && step % 3 == 0;
      final height = end
          ? 20.0
          : socket
          ? 10.0
          : 4.0;
      paint
        ..strokeWidth = end ? 3 : 1
        ..color = end ? trim : ivory.withValues(alpha: socket ? .63 : .30);
      canvas.drawLine(
        point - Offset(0, height),
        point + Offset(0, height),
        paint,
      );
      if (socket) {
        paint
          ..style = PaintingStyle.fill
          ..color = slate;
        canvas.drawCircle(point, 5, paint);
        paint.color = trim.withValues(alpha: .76);
        canvas.drawCircle(point, step == 0 ? 2.6 : 1.7, paint);
      }
      if (end) {
        final inward = step.sign * -1.0;
        final edge = Path()
          ..moveTo(point.dx + inward * 9, point.dy - 25)
          ..lineTo(point.dx, point.dy - 21)
          ..lineTo(point.dx, point.dy + 21)
          ..lineTo(point.dx + inward * 9, point.dy + 25);
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = trim;
        canvas.drawPath(edge, paint);
      }
    }
  }

  @override
  bool shouldRepaint(TrackBed old) => old.stage != stage;
}

class FractureField extends CustomPainter {
  FractureField({
    required this.motion,
    required this.before,
    required this.after,
    required this.preview,
    required this.reverse,
    required this.tone,
  }) : super(repaint: motion);

  final Animation<double> motion;
  final BattleView before, after;
  final BattleView? preview;
  final bool reverse;
  final Color tone;

  final _paint = Paint()..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    Offset point(num amount) => trackPoint(size, amount, reverse);
    final time = motion.value;
    final running = time < 1;
    final hit = after.strike > 0;
    final travels = running && after.tip != noPosition;
    final rebounds = travels && after.tip != after.pressure;
    final start = point(before.pressure);
    final contact = travels ? point(after.tip) : point(after.pressure);
    final land = point(after.pressure);
    final travel = phase(time, castEnd, impactAt, Curves.easeInQuad);
    final recoil = phase(time, impactAt, recoilEnd, Curves.easeOutQuart);
    final crack = !travels
        ? land
        : rebounds && time >= impactAt
        ? Offset.lerp(contact, land, recoil)!
        : Offset.lerp(start, contact, travel)!;

    if (preview case final next?) {
      if (next.tip != noPosition) {
        final forecast = point(next.tip);
        _dashes(canvas, land, forecast, next.strike > 0 ? foldGold : moss);
        if (next.echoStrike > 0) {
          final echo = point(next.echoTip);
          _dashes(canvas, land, echo, echoBlue);
          _diamond(canvas, echo, 14, echoBlue, outline: true);
        }
        if (next.strike > 0) {
          _diamond(canvas, forecast, 12, foldGold, outline: true);
        } else {
          _diamond(canvas, forecast, 7, moss, outline: true);
        }
        if (next.pressure != next.tip && next.pressure != after.pressure) {
          _diamond(canvas, point(next.pressure), 5, moss, outline: true);
        }
      }
      if (next.fold != noPosition && next.fold != after.fold) {
        _gate(canvas, point(next.fold), .52);
      }
    }

    final fold = time < foldChangeAt(after) ? before.fold : after.fold;
    final scar = time < foldChangeAt(after) ? before.scar : after.scar;
    final echo = visibleEcho(before, after, time);
    if (echo != noPosition) _echo(canvas, point(echo));
    if (scar != noPosition && scar != echo) {
      final p = point(scar);
      _diamond(canvas, p, 6, const Color(0xff704b3e));
      _paint
        ..color = ember.withValues(alpha: .72)
        ..strokeWidth = 1.5;
      canvas.drawLine(p + const Offset(-3, -3), p + const Offset(3, 3), _paint);
      canvas.drawLine(p + const Offset(-3, 3), p + const Offset(3, -3), _paint);
    }
    if (fold != noPosition) _gate(canvas, point(fold), 1);
    if (running &&
        !hit &&
        before.fold != after.fold &&
        fold == after.fold &&
        fold != noPosition) {
      _burst(canvas, point(fold), phase(time, castEnd, 1), foldGold);
    }

    if (travels && time > castEnd) {
      final returning = rebounds && time >= impactAt;
      final trailStart = returning ? contact : start;
      _paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = returning ? 3 : 5
        ..color = tone.withValues(alpha: .63 * (1 - phase(time, recoilEnd, 1)));
      canvas.drawLine(trailStart, crack, _paint);
      _paint.style = PaintingStyle.fill;
    }

    if (running && time >= impactAt && (hit || rebounds)) {
      final burst = phase(time, impactAt, 1, Curves.easeOutCubic);
      _burst(canvas, contact, burst, hit ? foldGold : fog);
      if (hit) {
        final sent = phase(time, impactAt, .82, Curves.easeOutCubic);
        final target = point(after.fracture == 1 ? 12 : -12);
        final front = Offset.lerp(contact, target, sent)!;
        final tail = Offset.lerp(
          contact,
          target,
          (sent - .33).clamp(0.0, 1.0),
        )!;
        _paint
          ..strokeWidth = 3
          ..color = foldGold.withValues(alpha: (1 - phase(time, .77, 1)) * .85);
        canvas.drawLine(tail, front, _paint);
      }
    }
    final echoImpact = echoAt(before, after);
    if (running && after.echoStrike > 0 && time >= echoImpact) {
      final progress = phase(time, echoImpact, 1, Curves.easeOutCubic);
      _burst(canvas, point(after.echoTip), progress, echoBlue);
    }

    _crack(canvas, crack, size.height, travels ? tone : ivory);
  }

  void _dashes(Canvas canvas, Offset from, Offset to, Color color) {
    final distance = to.dx - from.dx;
    _paint
      ..strokeWidth = 2
      ..color = color.withValues(alpha: .8);
    for (var x = 0.0; x < distance.abs(); x += 9) {
      canvas.drawLine(
        from + Offset(x * distance.sign, 0),
        from + Offset(math.min(x + 4, distance.abs()) * distance.sign, 0),
        _paint,
      );
    }
  }

  void _diamond(
    Canvas canvas,
    Offset p,
    double radius,
    Color color, {
    bool outline = false,
  }) {
    final path = Path()
      ..moveTo(p.dx, p.dy - radius)
      ..lineTo(p.dx + radius, p.dy)
      ..lineTo(p.dx, p.dy + radius)
      ..lineTo(p.dx - radius, p.dy)
      ..close();
    _paint
      ..style = outline ? PaintingStyle.stroke : PaintingStyle.fill
      ..strokeWidth = 1.5
      ..color = color;
    canvas.drawPath(path, _paint);
    _paint.style = PaintingStyle.fill;
  }

  void _gate(Canvas canvas, Offset p, double opacity) {
    final color = foldGold.withValues(alpha: opacity);
    _paint
      ..strokeWidth = 14
      ..color = foldGold.withValues(alpha: opacity * .18);
    canvas.drawLine(p - const Offset(0, 32), p + const Offset(0, 23), _paint);
    _paint
      ..strokeWidth = 1.3
      ..color = color;
    for (final sign in [-1, 1]) {
      final path = Path()
        ..moveTo(p.dx + sign * 8, p.dy - 31)
        ..lineTo(p.dx + sign * 14, p.dy - 12)
        ..lineTo(p.dx + sign * 14, p.dy + 12)
        ..lineTo(p.dx + sign * 8, p.dy + 23);
      _paint.style = PaintingStyle.stroke;
      canvas.drawPath(path, _paint);
    }
    _diamond(canvas, p, 9, color);
    _diamond(canvas, p, 4, ink);
    _diamond(canvas, p, 2, ivory.withValues(alpha: opacity));
  }

  void _echo(Canvas canvas, Offset p) {
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = echoBlue.withValues(alpha: .52);
    final ring = Rect.fromCenter(center: p, width: 25, height: 32);
    canvas.drawArc(ring, -.75, 2.1, false, _paint);
    canvas.drawArc(ring, 2.35, 2.1, false, _paint);
    _diamond(canvas, p, 7, echoBlue);
    _diamond(canvas, p, 3, ink);
  }

  void _burst(Canvas canvas, Offset center, double progress, Color color) {
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color.withValues(alpha: (1 - progress) * .7);
    canvas.drawCircle(center, 5 + progress * 29, _paint);
    _paint
      ..strokeWidth = 1
      ..color = color.withValues(alpha: (1 - progress) * .41);
    canvas.drawCircle(center, 4 + progress * 40, _paint);
    _paint.style = PaintingStyle.fill;
    for (var shard = 0; shard < 8; shard++) {
      final angle = shard * math.pi / 4 + .2;
      final vector = Offset(math.cos(angle), math.sin(angle));
      final reach = progress * (18 + shard % 3 * 9);
      canvas.drawLine(
        center + vector * reach,
        center + vector * (reach + 6),
        _paint,
      );
    }
  }

  void _crack(Canvas canvas, Offset p, double height, Color color) {
    final span = height * .31;
    final path = Path()
      ..moveTo(p.dx + 6, p.dy - span)
      ..lineTo(p.dx - 6, p.dy - span * .61)
      ..lineTo(p.dx + 4, p.dy - span * .30)
      ..lineTo(p.dx, p.dy)
      ..lineTo(p.dx + 7, p.dy + span * .35)
      ..lineTo(p.dx - 4, p.dy + span * .70)
      ..lineTo(p.dx + 2, p.dy + span);
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = color.withValues(alpha: .16);
    canvas.drawPath(path, _paint);
    _paint
      ..strokeWidth = 2
      ..color = color;
    canvas.drawPath(path, _paint);
    _paint.style = PaintingStyle.fill;
    canvas.drawCircle(p, 4.5, _paint);
  }

  @override
  bool shouldRepaint(FractureField old) =>
      old.before != before ||
      old.after != after ||
      old.preview != preview ||
      old.reverse != reverse ||
      old.tone != tone ||
      old.motion != motion;
}
