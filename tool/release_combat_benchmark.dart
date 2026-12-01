import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';
import 'package:riftborn/descent/campaign.dart';
import 'package:riftborn/display.dart';
import 'package:riftborn/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main(List<String> args) async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final root = GlobalKey();
  final frames = <FrameTiming>[];
  binding.addTimingsCallback(frames.addAll);
  final output = File(
    args.firstWhere((arg) => arg.startsWith('--report=')).substring(9),
  );
  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));
  Iterable<Element> descend(Element root) sync* {
    yield root;
    final children = <Element>[];
    root.visitChildren(children.add);
    for (final child in children) {
      yield* descend(child);
    }
  }

  Element? find(Key key) {
    final context = root.currentContext;
    if (context is! Element) return null;
    return descend(context)
        .where((element) => element.widget.key == key)
        .firstOrNull;
  }

  var pointer = 0;
  final actions = <(String, int, int)>[];
  Future<void> tap(String action, String id, [int ms = 150]) async {
    final element = find(ValueKey('descent-$id'));
    if (element == null) throw StateError('Missing $id');
    await Scrollable.ensureVisible(element);
    await binding.endOfFrame;
    final render = element.renderObject! as RenderBox;
    final offset = render.localToGlobal(render.size.center(Offset.zero));
    final view = View.of(element);
    final start = Timeline.now;
    final idNumber = ++pointer;
    binding.handlePointerEvent(
      PointerDownEvent(
        viewId: view.viewId,
        pointer: idNumber,
        position: offset,
      ),
    );
    binding.handlePointerEvent(
      PointerUpEvent(viewId: view.viewId, pointer: idNumber, position: offset),
    );
    await wait(ms);
    actions.add((action, start, Timeline.now));
  }

  try {
    runApp(Riftborn(key: root, store: _Store(args.contains('--muted'))));
    for (var i = 0; find(const ValueKey('descent-resume')) == null; i++) {
      if (i == 120) throw StateError('Start timed out');
      await wait(50);
    }
    await tap('route', 'resume', 550);
    await tap('enter', 'travel', 550);
    Future<void> play(int cell, String action) async {
      await tap('pick', 'hand-0');
      await tap('target', 'cell-$cell');
      await tap(action, 'play-self', 600);
    }

    await play(1, 'gate');
    await play(6, 'gate');
    await play(4, 'warp');
    await tap('echo-preview', 'echo');
    await tap('echo', 'echo', 600);
    await tap('turn-preview', 'enemy-preview');
    await tap('turn', 'pass', 600);
    final roundTwo = descend(root.currentContext! as Element).any((e) {
      final widget = e.widget;
      return widget is Text && widget.data == '第 2 回合';
    });
    if (!roundTwo) {
      throw StateError('The opening did not reach round two');
    }

    final info = await readDisplay();
    final hz =
        (info['compositorHz'] as num?) ??
        (info['applicationHz'] as num?) ??
        binding.platformDispatcher.views.first.display.refreshRate;
    final budget = 1000000 / hz;
    await wait(1200);
    final report = <String, Object?>{'display': info, 'args': args};
    final activeFrames = <FrameTiming>[];
    for (final (name, start, end) in actions) {
      final list = frames.where((f) {
        final time = f.timestampInMicroseconds(FramePhase.vsyncStart);
        return time >= start && time < end;
      }).toList();
      if (list.isEmpty) throw StateError('No timing samples for $name');
      if (name != 'route' && name != 'enter') activeFrames.addAll(list);
      report['$name-$start'] = {
        ..._stats(list, budget),
        'first_raster_end_us':
            list.first.timestampInMicroseconds(FramePhase.rasterFinish) - start,
      };
    }
    report['combat'] = _stats(activeFrames, budget);
    await output.writeAsString(jsonEncode(report));
    exit(0);
  } catch (error, stack) {
    await output.writeAsString('$error\n$stack');
    exit(1);
  }
}

Map<String, Object?> _stats(List<FrameTiming> frames, double budget) {
  Map<String, int> stats(Iterable<int> samples) {
    final sorted = samples.toList()..sort();
    if (sorted.isEmpty) return {};
    return {
      'p50': sorted[(sorted.length * .50).ceil() - 1],
      'p95': sorted[(sorted.length * .95).ceil() - 1],
      'max': sorted.last,
      'over_budget': sorted.where((value) => value > budget).length,
    };
  }

  return {
    'n': frames.length,
    'build': stats(frames.map((f) => f.buildDuration.inMicroseconds)),
    'raster': stats(frames.map((f) => f.rasterDuration.inMicroseconds)),
    'span': stats(frames.map((f) => f.totalSpan.inMicroseconds)),
  };
}

class _Store extends SharedPreferencesAsync {
  _Store(this.muted);
  final bool muted;

  @override
  Future<bool?> getBool(String key) async => muted;

  @override
  Future<String?> getString(String key) async =>
      key == DescentArchive.key ? '[42,0,[]]' : null;

  @override
  Future<void> setString(String key, String value) async {}
}
