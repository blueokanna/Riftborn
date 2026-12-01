import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_gpu/gpu.dart' as gpu;

import '../game/visuals.dart';
import '../src/rust/api/game.dart' as rules;

/// One immutable texture shared by all hands for the lifetime of a table.
class FoldAtlas {
  FoldAtlas(this.image);
  final ui.Image image;
  static const tileSize = 128;
  ui.Rect source(int shape) => ui.Rect.fromLTWH(
    (shape % 4) * tileSize.toDouble(),
    (shape ~/ 4) * tileSize.toDouble(),
    tileSize.toDouble(),
    tileSize.toDouble(),
  );

  static Future<FoldAtlas?> bake(List<rules.Template> templates) =>
      bakeArtwork(templates.map(linesOf).toList(), pigments);

  static Future<FoldAtlas?> bakeArtwork(
    List<List<(ui.Offset, ui.Offset)>> artwork,
    List<ui.Color> colors,
  ) async {
    try {
      final context = gpu.gpuContext;
      final library = await gpu.ShaderLibrary.fromAsset(
        'assets/fold.shaderbundle',
      );
      final pipeline = context.createRenderPipeline(
        library!['FoldVertex']!,
        library['FoldFragment']!,
      );
      final vertices = <double>[];
      final rows = (artwork.length + 3) ~/ 4;
      for (var i = 0; i < artwork.length; i++) {
        final lines = artwork[i];
        final bounds = lines
            .map((l) => ui.Rect.fromPoints(l.$1, l.$2))
            .reduce((a, b) => a.expandToInclude(b));
        final scale = 1.38 / math.max(bounds.longestSide, 1);
        final color = colors[i];
        final tile = ui.Offset(
          (i % 4 + .5) * .5 - 1,
          1 - (i ~/ 4 + .5) * 2 / rows,
        );
        for (final (start, end) in lines) {
          final a = (start - bounds.center) * scale,
              b = (end - bounds.center) * scale;
          final tangent = (b - a) / (b - a).distance;
          final normal = ui.Offset(-tangent.dy, tangent.dx);
          (ui.Offset, double) point(int section, int side) {
            final t = section / 8;
            final arch = math.sin(math.pi * t);
            final spread = side == 0 ? 0.0 : side * (.014 + .135 * arch);
            return (
              a + (b - a) * t + normal * (spread + .05 * arch),
              side == 0 ? .21 * arch : .018 * arch,
            );
          }

          for (var j = 0; j < 8; j++) {
            for (final wing in [-1, 1]) {
              void vertex((ui.Offset, double) p) => vertices.addAll([
                p.$1.dx,
                p.$1.dy,
                p.$2,
                normal.dx * wing,
                normal.dy * wing,
                .78,
                color.r,
                color.g,
                color.b,
                tile.dx,
                tile.dy,
                1 / rows,
              ]);
              final s = point(j, 0),
                  e = point(j + 1, 0),
                  outer = point(j, wing),
                  next = point(j + 1, wing);
              vertex(s);
              vertex(outer);
              vertex(e);
              vertex(e);
              vertex(outer);
              vertex(next);
            }
          }
        }
      }
      final bytes = Float32List.fromList(vertices).buffer.asByteData();
      final buffer = context.createDeviceBufferWithCopy(bytes);
      final texture = context.createTexture(
        gpu.StorageMode.devicePrivate,
        tileSize * 4,
        tileSize * rows,
      );
      final commands = context.createCommandBuffer();
      final pass = commands.createRenderPass(
        gpu.RenderTarget.singleColor(gpu.ColorAttachment(texture: texture)),
      );
      pass.bindPipeline(pipeline);
      pass.bindVertexBuffer(
        gpu.BufferView(
          buffer,
          offsetInBytes: 0,
          lengthInBytes: bytes.lengthInBytes,
        ),
      );
      pass.draw(vertices.length ~/ 12);
      final ready = Completer<bool>();
      commands.submit(completionCallback: ready.complete);
      if (!await ready.future) throw StateError('card atlas submission failed');
      return FoldAtlas(texture.asImage());
    } catch (error) {
      debugPrint('Fold atlas unavailable; using canvas card contours. $error');
      return null;
    }
  }
}
