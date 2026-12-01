import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../src/rust/api/game.dart' as rules;

const paper = Color(0xfff4f3e9);
const ink = Color(0xff203c34);
const forest = Color(0xff143f34);
const moss = Color(0xffc4e79b);
const amber = Color(0xffffc08b);
const muted = Color(0xff546a60);
const players = ['青苔', '琥珀'];
const owners = [moss, amber];
const names = [
  '潮线',
  '弯月',
  '溪阶',
  '拱芽',
  '枝杈',
  '飞檐',
  '游丝',
  '虹桥',
  '长汀',
  '折瀑',
  '蕨枝',
  '短羽',
];
const materials = [
  '海玻璃',
  '紫苏纸',
  '青瓷',
  '蜜蜡',
  '紫苏纸',
  '蜜蜡',
  '海玻璃',
  '青瓷',
  '蜜蜡',
  '海玻璃',
  '紫苏纸',
  '青瓷',
];
const pigments = [
  Color(0xff479e90),
  Color(0xff9674b5),
  Color(0xff709c65),
  Color(0xffc98350),
  Color(0xff9978b5),
  Color(0xffca8058),
  Color(0xff4c9e94),
  Color(0xff749963),
  Color(0xffb47b48),
  Color(0xff519a9b),
  Color(0xff9d79ae),
  Color(0xff68976b),
];

Offset rotatePoint(Offset p, int rotation) => switch (rotation % 4) {
  1 => Offset(-p.dy, p.dx),
  2 => -p,
  3 => Offset(p.dy, -p.dx),
  _ => p,
};

List<(Offset, Offset)> linesOf(rules.Template template) => [
  for (final s in template.strokes)
    (
      Offset(s.x.toDouble(), s.y.toDouble()),
      Offset(s.u.toDouble(), s.v.toDouble()),
    ),
];

// The variable-width midrib follows the rule edge and vanishes into its ports.
void ribbon(
  Canvas canvas,
  Offset a,
  Offset b,
  Color color,
  double width, {
  bool pins = true,
}) {
  final d = b - a;
  if (d.distanceSquared < 0.00001) return;
  final n = Offset(-d.dy, d.dx) / d.distance;
  final middle = (a + b) * .5;
  final blade = Path()..moveTo(a.dx, a.dy);
  var c = middle + n * width * 1.55;
  blade.quadraticBezierTo(c.dx, c.dy, b.dx, b.dy);
  c = middle - n * width * .68;
  blade.quadraticBezierTo(c.dx, c.dy, a.dx, a.dy);
  blade.close();
  canvas.drawPath(blade, Paint()..color = color);
  final rib = Path()..moveTo(a.dx, a.dy);
  c = middle + n * width * .26;
  rib.quadraticBezierTo(c.dx, c.dy, b.dx, b.dy);
  canvas.drawPath(
    rib,
    Paint()
      ..color = Color.lerp(color, Colors.white, .57)!
      ..strokeWidth = math.max(.018, width * .11)
      ..style = PaintingStyle.stroke,
  );
  if (pins) {
    for (final p in [a, b]) {
      canvas.drawCircle(p, width * .39, Paint()..color = forest);
      canvas.drawCircle(
        p,
        width * .22,
        Paint()..color = Color.lerp(color, Colors.white, .56)!,
      );
    }
  }
}

class SpecimenPainter extends CustomPainter {
  SpecimenPainter(this.template, this.color);
  final rules.Template template;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final lines = linesOf(template);
    final bounds = lines
        .map((l) => Rect.fromPoints(l.$1, l.$2))
        .reduce((a, b) => a.expandToInclude(b));
    final scale = math.min(
      size.width / (bounds.width + 1),
      size.height / (bounds.height + 1),
    );
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-bounds.center.dx, -bounds.center.dy);
    for (final (a, b) in lines) {
      ribbon(canvas, a, b, color, .23);
    }
  }

  @override
  bool shouldRepaint(SpecimenPainter old) =>
      old.template != template || old.color != color;
}

String reason(rules.Rule rule) => switch (rule) {
  rules.Rule.legal => '可以落定',
  rules.Rule.finished => '本局已结束',
  rules.Rule.stale => '回合已更新，请重新选牌',
  rules.Rule.unknownCard => '请选择当前手牌',
  rules.Rule.fixed => '这片景物已经固定',
  rules.Rule.outside => '将所有端点移入画境',
  rules.Rule.crossing => '线条只能在亮色接口相接',
  rules.Rule.overlap => '已有景物占用这条边',
  rules.Rule.detached => '至少连接一个公共接口',
  rules.Rule.unchanged => '拖动景物或旋转方向',
  rules.Rule.angle => '每次旋转四分之一圈',
};
