import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../src/rust/api/descent.dart';
import 'campaign.dart';
import 'style.dart';

(String, IconData, Color) enemyIntent(DescentEnemy enemy, int allies) {
  if (enemy.staggered) return ('已打断', Icons.block, nickel);
  return switch (enemy.intent) {
    DescentIntent.march => (
      '前进 ${enemy.power}',
      Icons.keyboard_double_arrow_down,
      copper,
    ),
    DescentIntent.attack when enemy.cell ~/ 3 > enemy.reach => (
      '射程外',
      Icons.link_off,
      nickel,
    ),
    DescentIntent.attack => ('攻击 ${enemy.power}', Icons.crisis_alert, danger),
    DescentIntent.fortify => (
      '推进并加甲 ${enemy.power}',
      Icons.shield_outlined,
      jade,
    ),
    DescentIntent.summon => ('召唤猎犬', Icons.add_circle_outline, jade),
    DescentIntent.sweep => (
      '扫掠 ${enemy.power + allies * 2}',
      Icons.waves,
      danger,
    ),
  };
}

class CombatBoard extends StatelessWidget {
  const CombatBoard({
    super.key,
    required this.view,
    required this.forecast,
    required this.echoPreview,
    required this.previous,
    required this.motion,
    required this.legal,
    required this.hot,
    required this.onAim,
    required this.onTap,
    required this.onInspect,
  });

  final DescentView view;
  final DescentView? forecast;
  final bool echoPreview;
  final DescentView? previous;
  final Animation<double> motion;
  final List<int> legal;
  final int? hot;
  final ValueChanged<int?> onAim;
  final void Function(int, PointerDeviceKind) onTap;
  final ValueChanged<DescentEnemy> onInspect;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(11),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final field = _FieldGeometry(size);
        final small = size.width < 510;
        final foes = {for (final enemy in view.enemies) enemy.cell: enemy};
        final survivors = {for (final enemy in view.enemies) enemy.id: enemy};
        final before = {
          for (final enemy in previous?.enemies ?? const <DescentEnemy>[])
            enemy.id: enemy,
        };
        final prediction = forecast == null
            ? null
            : {for (final enemy in forecast!.enemies) enemy.id: enemy};
        final steps = <int, List<DescentStep>>{};
        for (final step in view.steps) {
          (steps[step.id] ??= []).add(step);
        }
        final actors = [
          for (final enemy in view.enemies)
            _FoeMotion(
              enemy,
              field,
              steps[enemy.id] ?? const [],
              arrived: previous != null && !before.containsKey(enemy.id),
              damage: (before[enemy.id]?.hp ?? enemy.hp) - enemy.hp,
            ),
          if (motion.value < 1)
            for (final enemy in before.values)
              if (!survivors.containsKey(enemy.id))
                _FoeMotion(
                  enemy,
                  field,
                  steps[enemy.id] ?? const [],
                  gone: true,
                  damage: enemy.hp,
                ),
        ];
        final moved = {
          for (final enemy in forecast?.enemies ?? const <DescentEnemy>[])
            if (view.enemies.any(
              (old) => old.id == enemy.id && old.cell != enemy.cell,
            ))
              enemy.cell: enemy,
        };
        final light = view.row == 3
            ? const Color(0xffc9692f)
            : view.row == 6
            ? const Color(0xff806abc)
            : const Color(0xff329887);
        return Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const Image(
                    image: AssetImage(tracksArt),
                    fit: BoxFit.cover,
                    alignment: Alignment(0, .11),
                    filterQuality: FilterQuality.low,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(.04, -.53),
                        radius: .80,
                        colors: [
                          light.withValues(alpha: .28),
                          const Color(0x06121f20),
                          const Color(0xd9091415),
                        ],
                        stops: const [0, .44, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                isComplex: true,
                painter: _TrackPainter(
                  view,
                  field,
                  legal,
                  hot,
                  forecast,
                  echoPreview,
                ),
              ),
            ),
            for (var lane = 0; lane < 3; lane++)
              Positioned(
                left: field.cell(lane + 9).center.dx - 30,
                top: 7,
                width: 60,
                child: Text(
                  ['左线', '中线', '右线'][lane],
                  textAlign: TextAlign.center,
                  style: mono(small ? 10 : 12, color: chalk),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 5,
              child: Text(
                '入口',
                textAlign: TextAlign.center,
                style: mono(10, color: copper),
              ),
            ),
            for (final enemy in moved.values)
              Positioned.fromRect(
                rect: field.cell(enemy.cell).deflate(5),
                child: IgnorePointer(
                  child: Container(
                    alignment: Alignment.topRight,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: (echoPreview ? lilac : jade).withValues(
                        alpha: .07,
                      ),
                      border: Border.all(
                        color: (echoPreview ? lilac : jade).withValues(
                          alpha: .55,
                        ),
                      ),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(
                      Icons.location_on_outlined,
                      color: echoPreview ? lilac : jade,
                      size: small ? 14 : 17,
                    ),
                  ),
                ),
              ),
            IgnorePointer(
              child: Flow(
                clipBehavior: Clip.none,
                delegate: _EnemyLayer(actors, motion),
                children: [
                  for (final actor in actors)
                    RepaintBoundary(
                      key: ValueKey(actor.enemy.id),
                      child: _EnemyToken(
                        enemy: actor.enemy,
                        allies: math.max(0, view.enemies.length - 1),
                        small: small,
                        damage: actor.damage,
                        motion: motion,
                        delta: prediction == null || actor.gone
                            ? 0
                            : actor.enemy.hp -
                                  (prediction[actor.enemy.id]?.hp ?? 0),
                      ),
                    ),
                ],
              ),
            ),
            if (motion.value < 1)
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    willChange: true,
                    painter: _ImpactPainter(
                      view: view,
                      before: before,
                      survivors: survivors,
                      steps: steps,
                      field: field,
                      motion: motion,
                    ),
                  ),
                ),
              ),
            for (var cell = 0; cell < 12; cell++)
              Positioned.fromRect(
                rect: field.cell(cell),
                child: _CellInput(
                  key: ValueKey('descent-cell-$cell'),
                  label:
                      foes[cell]?.name ??
                      '第 ${cell % 3 + 1} 线，第 ${cell ~/ 3 + 1} 格',
                  legal: legal.contains(cell),
                  onAim: (entered) => onAim(entered ? cell : null),
                  onTap: legal.contains(cell)
                      ? (details) => onTap(cell, details.kind)
                      : foes[cell] == null
                      ? null
                      : (_) => onInspect(foes[cell]!),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _FoeMotion {
  _FoeMotion(
    this.enemy,
    this.field,
    this.steps, {
    this.arrived = false,
    this.gone = false,
    required this.damage,
  }) : rect = field.cell(enemy.cell);

  final DescentEnemy enemy;
  final _FieldGeometry field;
  final List<DescentStep> steps;
  final Rect rect;
  final bool arrived;
  final bool gone;
  final int damage;

  (Offset, double) pose(double time) {
    if (time >= 1) return (rect.center, gone ? 0 : 1);
    final opacity = gone ? (1 - time) * .8 : 1.0;
    if (steps.isEmpty) return (rect.center, arrived ? time : opacity);

    final progress = time * steps.length;
    final index = progress.floor().clamp(0, steps.length - 1);
    final step = steps[index];
    final local = (progress - index).clamp(0.0, 1.0);
    final from = field.cell(step.from).center;
    final to = field.cell(step.to).center;
    return step.warp
        ? (local < .5 ? from : to, opacity * (1 - local * 2).abs())
        : (Offset.lerp(from, to, Curves.easeOut.transform(local))!, opacity);
  }
}

class _EnemyLayer extends FlowDelegate {
  _EnemyLayer(this.actors, this.motion) : super(repaint: motion);

  final List<_FoeMotion> actors;
  final Animation<double> motion;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tight(actors[i].rect.size * .96);

  @override
  void paintChildren(FlowPaintingContext context) {
    final time = motion.value;
    for (final (index, actor) in actors.indexed) {
      final (center, opacity) = actor.pose(time);
      if (opacity == 0) continue;
      context.paintChild(
        index,
        transform: Matrix4.translationValues(
          center.dx - actor.rect.width * .48,
          center.dy - actor.rect.height * .48,
          0,
        ),
        opacity: opacity,
      );
    }
  }

  @override
  bool shouldRelayout(covariant _EnemyLayer old) =>
      old.actors.length != actors.length ||
      actors.indexed.any(
        (entry) => old.actors[entry.$1].rect.size != entry.$2.rect.size,
      );

  @override
  bool shouldRepaint(covariant _EnemyLayer old) =>
      old.actors != actors || old.motion != motion;
}

class _CellInput extends StatelessWidget {
  const _CellInput({
    super.key,
    required this.label,
    required this.legal,
    required this.onAim,
    required this.onTap,
  });
  final String label;
  final bool legal;
  final ValueChanged<bool> onAim;
  final GestureTapUpCallback? onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
    onEnter: legal ? (_) => onAim(true) : null,
    onExit: legal ? (_) => onAim(false) : null,
    child: Semantics(
      label: label,
      button: onTap != null,
      onTap: onTap == null
          ? null
          : () => onTap!(TapUpDetails(kind: PointerDeviceKind.touch)),
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTapUp: onTap,
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _EnemyToken extends StatelessWidget {
  const _EnemyToken({
    required this.enemy,
    required this.allies,
    required this.small,
    required this.delta,
    required this.damage,
    required this.motion,
  });
  final DescentEnemy enemy;
  final int allies;
  final bool small;
  final int delta;
  final int damage;
  final Animation<double> motion;

  @override
  Widget build(BuildContext context) {
    final (intent, icon, tint) = enemyIntent(enemy, allies);
    return LayoutBuilder(
      builder: (context, box) {
        final h = box.maxHeight;
        final pill = h < 72 ? 16.0 : 20.0;
        final roomForSideLabel = !small && box.maxWidth >= 175;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: roomForSideLabel ? -h * .14 : -h * .08,
              bottom: roomForSideLabel ? 4 : 8,
              width: math.min(box.maxWidth * 1.06, h * 1.75),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const RadialGradient(
                    colors: [Color(0x3dfff0d8), Colors.transparent],
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Align(
                      alignment: const Alignment(0, .75),
                      child: Container(
                        width: h * .69,
                        height: h * .16,
                        decoration: const BoxDecoration(
                          shape: BoxShape.rectangle,
                          borderRadius: BorderRadius.all(
                            Radius.elliptical(40, 9),
                          ),
                          gradient: RadialGradient(
                            colors: [Color(0xd9000000), Colors.transparent],
                          ),
                        ),
                      ),
                    ),
                    Image.asset(
                      foeArt(enemy.kind),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.low,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: roomForSideLabel ? 6 : 0,
              left: roomForSideLabel ? 9 : 2,
              child: Container(
                height: pill,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: soot.withValues(alpha: .96),
                  border: Border.all(color: tint.withValues(alpha: .62)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: small ? 11 : 13, color: tint),
                    const SizedBox(width: 3),
                    Text(
                      h < 60 && intent.startsWith('推进')
                          ? '加甲 ${enemy.power}'
                          : intent,
                      style: mono(small ? 9 : 11, color: tint),
                    ),
                  ],
                ),
              ),
            ),
            if (enemy.exposed || delta > 0 || (damage > 0 && motion.value < 1))
              Positioned(
                right: 1,
                top: pill + 3,
                child: Stack(
                  alignment: Alignment.topRight,
                  children: [
                    if (enemy.exposed || delta > 0)
                      _badge(delta > 0 ? '−$delta' : '破绽', jade),
                    if (delta <= 0 && damage > 0 && motion.value < 1)
                      FadeTransition(
                        opacity: ReverseAnimation(motion),
                        child: _badge('−$damage', danger),
                      ),
                  ],
                ),
              ),
            Positioned(
              bottom: 1,
              width: math.min(box.maxWidth - 12, small ? 78 : 100),
              child: Container(
                padding: const EdgeInsets.fromLTRB(5, 1, 5, 3),
                decoration: BoxDecoration(
                  color: const Color(0xf50c1516),
                  border: Border.all(color: edge.withValues(alpha: .9)),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!small && h >= 81)
                      Text(
                        enemy.name,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 11,
                          color: chalk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    Text(
                      '${enemy.hp}/${enemy.maxHp}${enemy.guard > 0 ? '  ◇${enemy.guard}' : ''}',
                      style: mono(small ? 9 : 11, color: chalk),
                    ),
                    const SizedBox(height: 1),
                    LinearProgressIndicator(
                      value: enemy.hp / enemy.maxHp,
                      minHeight: 3,
                      color: danger,
                      backgroundColor: const Color(0xff543d3a),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _badge(String text, Color color) => DecoratedBox(
    decoration: BoxDecoration(
      color: soot.withValues(alpha: .95),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(text, style: mono(small ? 10 : 13, color: color)),
    ),
  );
}

class _FieldGeometry {
  _FieldGeometry(this.size);
  final Size size;

  Rect cell(int id) {
    final rank = id ~/ 3;
    final yStep = (size.height - 46) / 4;
    final width = math.min(size.width * (.91 - rank * .035), 900.0);
    return Rect.fromLTWH(
      (size.width - width) / 2 + (id % 3) * width / 3 + 3,
      25 + (3 - rank) * yStep + 2,
      width / 3 - 6,
      yStep - 4,
    );
  }

  Offset foot(int cell) {
    final rect = this.cell(cell);
    return rect.center + Offset(0, rect.height * .23);
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(
    this.view,
    this.field,
    this.legal,
    this.hot,
    this.forecast,
    this.echoPreview,
  );
  final DescentView view;
  final _FieldGeometry field;
  final List<int> legal;
  final int? hot;
  final DescentView? forecast;
  final bool echoPreview;

  @override
  void paint(Canvas canvas, Size size) {
    for (var lane = 0; lane < 3; lane++) {
      final front = field.cell(lane);
      final back = field.cell(lane + 9);
      for (final side in [-1, 1]) {
        final a = Offset(
          back.center.dx + side * back.width * .44,
          back.top - 4,
        );
        final b = Offset(
          front.center.dx + side * front.width * .44,
          front.bottom + 9,
        );
        canvas.drawLine(
          a,
          b,
          Paint()
            ..color = const Color(0xe80a1010)
            ..strokeWidth = 5,
        );
        canvas.drawLine(
          a,
          b,
          Paint()
            ..color = const Color(0x92768a7c)
            ..strokeWidth = 1,
        );
      }
    }
    for (var i = 0; i < 12; i++) {
      final rect = field.cell(i);
      final path = Path()
        ..moveTo(rect.left + 9, rect.top)
        ..lineTo(rect.right - 9, rect.top)
        ..lineTo(rect.right, rect.top + 9)
        ..lineTo(rect.right, rect.bottom - 6)
        ..lineTo(rect.right - 6, rect.bottom)
        ..lineTo(rect.left + 6, rect.bottom)
        ..lineTo(rect.left, rect.bottom - 6)
        ..lineTo(rect.left, rect.top + 9)
        ..close();
      final active = legal.contains(i);
      final vent = view.vents.contains(i);
      final tint = vent
          ? copper
          : active
          ? jade
          : const Color(0xff77958a);
      canvas.drawPath(
        path.shift(const Offset(0, 3)),
        Paint()..color = const Color(0xad050a0a),
      );
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tint.withValues(
                alpha: i == hot
                    ? .36
                    : active || vent
                    ? .17
                    : .06,
              ),
              const Color(0xa50c1717),
            ],
          ).createShader(rect),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = i == hot
              ? jade
              : vent
              ? copper
              : active
              ? const Color(0xb291f7d2)
              : const Color(0x887a9389)
          ..strokeWidth = active ? 1.15 : .67
          ..style = PaintingStyle.stroke,
      );
      if (vent) {
        canvas.save();
        canvas.clipPath(path);
        final stripe = Paint()
          ..color = copper.withValues(alpha: .21)
          ..strokeWidth = 2;
        for (var x = rect.left - 10; x < rect.right + 18; x += 9) {
          canvas.drawLine(
            Offset(x, rect.bottom),
            Offset(x + 10, rect.bottom - 7),
            stripe,
          );
          canvas.drawLine(
            Offset(x, rect.top + 7),
            Offset(x + 10, rect.top),
            stripe,
          );
        }
        canvas.restore();
      }
      if (active && !view.enemies.any((enemy) => enemy.cell == i)) {
        final p = rect.center;
        final tick = Paint()
          ..color = jade.withValues(alpha: .5)
          ..strokeWidth = 1;
        canvas.drawLine(p - const Offset(4, 0), p + const Offset(4, 0), tick);
        canvas.drawLine(p - const Offset(0, 4), p + const Offset(0, 4), tick);
      }
      final rivet = Paint()..color = tint.withValues(alpha: .52);
      canvas.drawCircle(rect.bottomLeft + const Offset(9, -4), 1.3, rivet);
      canvas.drawCircle(rect.bottomRight + const Offset(-9, -4), 1.3, rivet);
    }
    final gates = forecast ?? view;
    if (gates.gateA != noCell && gates.gateB != noCell) {
      final a = field.foot(gates.gateA);
      final b = field.foot(gates.gateB);
      final middle = Offset((a.dx + b.dx) / 2, math.min(a.dy, b.dy) - 22);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(middle.dx, middle.dy, b.dx, b.dy);
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0x2691f7d2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      final metric = path.computeMetrics().firstOrNull;
      if (metric != null) {
        final dashes = Path();
        for (var i = 0.0; i < metric.length; i += 8) {
          dashes.addPath(metric.extractPath(i, i + 3), Offset.zero);
        }
        canvas.drawPath(
          dashes,
          Paint()
            ..color = jade.withValues(alpha: .62)
            ..strokeWidth = 1.45
            ..style = PaintingStyle.stroke,
        );
      }
    }
    if (gates.gateA != noCell) {
      _gate(canvas, gates.gateA, gates.gateB != noCell);
    }
    if (gates.gateB != noCell) _gate(canvas, gates.gateB, true);
    final trace = echoPreview ? view : forecast ?? view;
    if (trace.echoCell != noCell) {
      final entry = field.cell(trace.echoCell);
      final marker = entry.deflate(4);
      canvas.drawRRect(
        RRect.fromRectAndRadius(marker, const Radius.circular(7)),
        Paint()
          ..color = lilac.withValues(alpha: echoPreview ? .92 : .61)
          ..style = PaintingStyle.stroke
          ..strokeWidth = echoPreview ? 2.3 : 1.2,
      );
      final p = entry.topLeft + const Offset(14, 9);
      final glyph = Path()
        ..moveTo(p.dx, p.dy - 4)
        ..lineTo(p.dx + 5, p.dy)
        ..lineTo(p.dx, p.dy + 4)
        ..lineTo(p.dx - 5, p.dy)
        ..close();
      canvas.drawPath(glyph, Paint()..color = lilac);
      if (echoPreview &&
          trace.echo == DescentEcho.sweep &&
          !view.enemies.any(
            (enemy) =>
                enemy.cell == trace.echoCell && enemy.id != trace.echoEnemy,
          )) {
        for (var cell = trace.echoCell % 3; cell < 12; cell += 3) {
          final rect = field.cell(cell).deflate(2);
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(7)),
            Paint()..color = lilac.withValues(alpha: .12),
          );
        }
      }
    }
    for (final step in forecast?.steps ?? <DescentStep>[]) {
      _arrow(
        canvas,
        field.foot(step.from),
        field.foot(step.to),
        echoPreview
            ? lilac
            : step.warp
            ? jade
            : copper,
      );
    }
  }

  void _gate(Canvas canvas, int cell, bool connected) {
    final c = field.foot(cell);
    final span = math.min(field.cell(cell).width * .33, 34.0);
    final color = connected ? jade : copper;
    final well = Rect.fromCenter(
      center: c,
      width: span * 1.95,
      height: span * .9,
    );
    final glow = Rect.fromCenter(
      center: c,
      width: span * 2.8,
      height: span * 1.5,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: .29), Colors.transparent],
        ).createShader(glow),
    );
    canvas.drawOval(
      well,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xe5051215),
            color.withValues(alpha: .25),
            color.withValues(alpha: .74),
          ],
          stops: const [0, .68, 1],
        ).createShader(well),
    );
    for (final scale in [1.0, .67]) {
      final path = Path();
      for (var i = 0; i < 8; i++) {
        final angle = math.pi * i / 4;
        final p =
            c +
            Offset(
              math.cos(angle) * span * scale,
              math.sin(angle) * span * scale * .44,
            );
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: scale)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.65,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TrackPainter old) =>
      old.view != view ||
      old.forecast != forecast ||
      old.hot != hot ||
      old.echoPreview != echoPreview ||
      old.legal != legal ||
      old.field.size != field.size;
}

void _arrow(Canvas canvas, Offset from, Offset to, Color color) {
  final vector = to - from;
  if (vector.distance < 14) return;
  final unit = vector / vector.distance;
  final normal = Offset(-unit.dy, unit.dx);
  final tip = to - unit * 7;
  final tail = tip - unit * 9;
  final paint = Paint()
    ..color = color
    ..strokeWidth = 2.4
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(
    from + unit * 7,
    tip,
    Paint()
      ..color = const Color(0xd9091415)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round,
  );
  canvas.drawLine(from + unit * 7, tip, paint);
  canvas.drawLine(tip, tail + normal * 5, paint);
  canvas.drawLine(tip, tail - normal * 5, paint);
}

class _ImpactPainter extends CustomPainter {
  _ImpactPainter({
    required this.view,
    required this.before,
    required this.survivors,
    required this.steps,
    required this.field,
    required this.motion,
  }) : warps = view.steps.where((step) => step.warp).toList(),
       warpTint = view.events.any((event) => event.startsWith('折返'))
           ? lilac
           : jade,
       super(repaint: motion);
  final DescentView view;
  final Map<int, DescentEnemy> before;
  final Map<int, DescentEnemy> survivors;
  final Map<int, List<DescentStep>> steps;
  final _FieldGeometry field;
  final Animation<double> motion;
  final List<DescentStep> warps;
  final Color warpTint;

  @override
  void paint(Canvas canvas, Size size) {
    final time = motion.value;
    if (time >= 1) return;
    final life = 1 - time;
    final paint = Paint()..strokeWidth = 1.7;
    for (final old in before.values) {
      final after = survivors[old.id];
      if (after != null && after.hp >= old.hp && after.guard >= old.guard) {
        continue;
      }
      final point = field.foot(
        after?.cell ?? steps[old.id]?.last.to ?? old.cell,
      );
      paint
        ..color = copper.withValues(alpha: life * .8)
        ..strokeWidth = 1.7;
      for (var index = 0; index < 9; index++) {
        final angle = math.pi * index * 2 / 9 + old.id;
        final direction = Offset(math.cos(angle), math.sin(angle) * .64);
        final radius = 14 + time * 45;
        canvas.drawLine(
          point + direction * radius,
          point + direction * (radius + 9 * life),
          paint,
        );
      }
    }
    for (final step in warps) {
      for (final cell in [step.from, step.to]) {
        final point = field.foot(cell);
        final radius = 8 + time * 32;
        final flare = Rect.fromCenter(
          center: point,
          width: radius * 2,
          height: radius * .9,
        );
        paint
          ..style = PaintingStyle.fill
          ..color = warpTint.withValues(alpha: life * .20);
        canvas.drawOval(flare.inflate(4), paint);
        canvas.drawOval(
          flare,
          paint
            ..color = warpTint.withValues(alpha: life * .86)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
      }
      _arrow(
        canvas,
        field.foot(step.from),
        field.foot(step.to),
        warpTint.withValues(alpha: life),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ImpactPainter old) =>
      old.view != view || old.motion != motion || old.field.size != field.size;
}
