import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../src/rust/api/descent.dart';
import 'campaign.dart';
import 'style.dart';

class ShaftRoute extends StatefulWidget {
  const ShaftRoute({super.key, required this.campaign, required this.relics});
  final Campaign campaign;
  final List<DescentRelic> relics;

  @override
  State<ShaftRoute> createState() => _ShaftRouteState();
}

class _ShaftRouteState extends State<ShaftRoute> {
  int? _choice;

  @override
  Widget build(BuildContext context) {
    final view = widget.campaign.view;
    final lanes = [
      for (var lane = 0; lane < 3; lane++)
        if (view.row == view.sectorRows - 1
            ? lane == 1
            : view.path.isEmpty || (view.path.last - lane).abs() <= 1)
          lane,
    ];
    final selected = lanes.contains(_choice)
        ? _choice!
        : lanes.contains(1)
        ? 1
        : lanes.first;
    final (_, icon, tint, text) = nodeInfo(view.route[view.row * 3 + selected]);
    final name = view.routeNames[view.row * 3 + selected];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > 755;
        final compactHeight = (box.maxHeight - 205).clamp(245.0, 490.0);
        final encounter = wide || view.endless
            ? widget.campaign.forecast(DescentCommand.travel, selected)
            : null;
        final map = _RouteMap(
          view: view,
          active: lanes,
          selected: selected,
          onSelect: (lane) => setState(() => _choice = lane),
        );
        final details = Container(
          padding: EdgeInsets.all(wide ? 21 : 12),
          decoration: shaftPanel(tint: tint.withValues(alpha: .57)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(icon, size: 20, color: tint),
                  const SizedBox(width: 9),
                  Expanded(child: Text(name, style: display(wide ? 24 : 18))),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                text,
                style: TextStyle(
                  color: nickel,
                  fontSize: wide ? 14 : 12,
                  height: 1.35,
                ),
              ),
              if (encounter?.phase == DescentPhase.fight && view.endless) ...[
                const SizedBox(height: 8),
                Text(
                  terrainInfo(encounter!.terrain).$3,
                  style: TextStyle(
                    color: terrainInfo(encounter.terrain).$2,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
              if (wide && encounter?.phase == DescentPhase.fight) ...[
                const Divider(height: 27),
                _FormationPreview(encounter!),
              ],
              if (wide && view.relics.isNotEmpty) ...[
                const Divider(height: 33),
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    for (final id in view.relics)
                      Tooltip(
                        message: widget.relics[id].text,
                        child: Text(
                          widget.relics[id].name,
                          style: mono(11, color: jade),
                        ),
                      ),
                  ],
                ),
              ],
              if (wide) ...[
                const SizedBox(height: 12),
                _depart(name, selected),
              ],
            ],
          ),
        );
        final content = SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            view.endless ? '第 ${view.sector} 井区' : '下井路线',
                            style: display(wide ? 37 : 25),
                          ),
                        ),
                        Text(view.depthLabel, style: mono(12, color: copper)),
                      ],
                    ),
                  ),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: (box.maxHeight - 64).clamp(370.0, 680.0),
                            child: map,
                          ),
                        ),
                        const SizedBox(width: 23),
                        SizedBox(width: 285, child: details),
                      ],
                    )
                  else ...[
                    SizedBox(height: compactHeight, child: map),
                    const SizedBox(height: 9),
                    details,
                  ],
                ],
              ),
            ),
          ),
        );
        return wide
            ? content
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: content),
                  const Divider(height: 8),
                  _depart(name, selected),
                ],
              );
      },
    );
  }

  Widget _depart(String name, int selected) => ShaftButton(
    '前往$name',
    key: const ValueKey('descent-travel'),
    primary: true,
    icon: Icons.arrow_downward,
    onPressed: () => widget.campaign.apply(DescentCommand.travel, selected),
  );
}

class _FormationPreview extends StatelessWidget {
  const _FormationPreview(this.encounter);
  final DescentView encounter;

  @override
  Widget build(BuildContext context) {
    final enemies = {for (final enemy in encounter.enemies) enemy.cell: enemy};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('初始阵型', style: display(14)),
        const SizedBox(height: 7),
        for (var rank = 3; rank >= 0; rank--)
          Row(
            children: [
              for (var lane = 0; lane < 3; lane++)
                Expanded(
                  child: _tile(rank * 3 + lane, enemies[rank * 3 + lane]),
                ),
            ],
          ),
        const SizedBox(height: 3),
        Center(
          child: Text('入口', style: mono(10, color: copper)),
        ),
      ],
    );
  }

  Widget _tile(int cell, DescentEnemy? enemy) {
    final vent = encounter.vents.contains(cell);
    final tint = encounter.endless ? terrainInfo(encounter.terrain).$2 : copper;
    return Container(
      margin: const EdgeInsets.all(2),
      height: 24,
      decoration: BoxDecoration(
        color: vent ? tint.withValues(alpha: .15) : soot,
        border: Border.all(color: vent ? tint : edge),
        borderRadius: BorderRadius.circular(2),
      ),
      child: enemy == null
          ? null
          : Tooltip(
              message: '${enemy.name} · ${enemy.hp} 生命',
              child: Image.asset(foeArt(enemy.kind), fit: BoxFit.contain),
            ),
    );
  }
}

Offset _stopAt(Size size, int row, int lane, int rows) =>
    Offset(size.width * (.205 + lane * .295), (row + .5) * size.height / rows);

class _RouteMap extends StatelessWidget {
  const _RouteMap({
    required this.view,
    required this.active,
    required this.selected,
    required this.onSelect,
  });
  final DescentView view;
  final List<int> active;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(11),
    child: LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final nodeWidth = (size.width * .24).clamp(62.0, 112.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            const Image(
              image: AssetImage(shaftArt),
              fit: BoxFit.cover,
              alignment: Alignment(.32, .12),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xdd0a1618),
                    Color(0xe5111d1b),
                    Color(0xe82a1910),
                    Color(0xee0a1113),
                  ],
                  stops: [0, .36, .68, 1],
                ),
              ),
            ),
            CustomPaint(painter: _RouteLines(view, active)),
            for (var row = 0; row < view.sectorRows; row++)
              for (final lane in row == view.sectorRows - 1 ? [1] : [0, 1, 2])
                Positioned.fromRect(
                  rect: Rect.fromCenter(
                    center: _stopAt(size, row, lane, view.sectorRows),
                    width: nodeWidth,
                    height: math.min(42, size.height / view.sectorRows - 4),
                  ),
                  child: _marker(row, lane),
                ),
          ],
        );
      },
    ),
  );

  Widget _marker(int row, int lane) {
    final (label, icon, tint, details) = nodeInfo(view.route[row * 3 + lane]);
    final name = view.routeNames[row * 3 + lane];
    final reachable = row == view.row && active.contains(lane);
    final chosen = row < view.path.length && view.path[row] == lane;
    final current = reachable && selected == lane;
    final color = reachable || chosen ? tint : nickel;
    return Tooltip(
      message: '$name\n$details',
      child: Material(
        color: current
            ? const Color(0xff283c34)
            : chosen
            ? const Color(0xff26382f)
            : const Color(0xff172123),
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: reachable
                ? color
                : chosen
                ? jade.withValues(alpha: .6)
                : edge,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: InkWell(
          key: ValueKey('descent-stop-$row-$lane'),
          onTap: reachable ? () => onSelect(lane) : null,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(chosen ? Icons.check : icon, size: 14, color: color),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ).copyWith(color: current ? chalk : color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RouteLines extends CustomPainter {
  _RouteLines(this.view, this.active);
  final DescentView view;
  final List<int> active;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = view.sectorRows;
    final band = size.height / rows;
    canvas.drawRect(
      Rect.fromLTWH(0, view.row * band, size.width, band),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x315dc59d), Color(0x2c5dc59d), Color(0x0b5dc59d)],
        ).createShader(Offset.zero & size),
    );
    for (var row = 1; row < rows; row++) {
      final y = row * band;
      canvas.drawLine(
        Offset(15, y),
        Offset(size.width - 15, y),
        Paint()..color = const Color(0x28598474),
      );
    }
    for (var row = 0; row < rows - 1; row++) {
      for (var lane = 0; lane < 3; lane++) {
        for (final to
            in row == rows - 2
                ? [1]
                : [0, 1, 2].where((to) => (lane - to).abs() <= 1)) {
          final start = _stopAt(size, row, lane, rows);
          final end = _stopAt(size, row + 1, to, rows);
          final marked =
              row < view.path.length &&
              view.path[row] == lane &&
              (row + 1 < view.path.length
                  ? view.path[row + 1] == to
                  : active.contains(to));
          final half = (end.dy + start.dy) / 2;
          canvas.drawPath(
            Path()
              ..moveTo(start.dx, start.dy)
              ..cubicTo(start.dx, half, end.dx, half, end.dx, end.dy),
            Paint()
              ..color = marked
                  ? jade.withValues(alpha: .82)
                  : nickel.withValues(alpha: .29)
              ..style = PaintingStyle.stroke
              ..strokeWidth = marked ? 2.1 : .9,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RouteLines old) => old.view != view;
}
