import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:riftborn/descent/campaign.dart';
import 'package:riftborn/display.dart';
import 'package:riftborn/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fracture_test.dart' show waitFor;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Records native frame timings for placement, warp and foldback', (
    tester,
  ) async {
    Finder control(String id) => find.byKey(ValueKey('descent-$id'));
    final frames = <FrameTiming>[];
    final periods = <(String, int, int)>[];
    final displays = <String, Object?>{};
    final collect = frames.addAll;
    binding.addTimingsCallback(collect);
    try {
      Future<void> wait(int milliseconds) async {
        await tester.runAsync(
          () => Future<void>.delayed(Duration(milliseconds: milliseconds)),
        );
      }

      for (final run in ['cold', 'warm']) {
        await tester.pumpWidget(Riftborn(store: _BenchmarkStore()));
        await waitFor(tester, () => control('resume').evaluate().isNotEmpty);
        await tester.tap(control('resume'));
        await tester.pumpAndSettle();
        displays[run] = {
          'flutter_hz': tester.view.display.refreshRate,
          ...await readDisplay(),
        };

        Future<void> press(
          String id,
          String action, [
          int settleMs = 120,
        ]) async {
          final start = Timeline.now;
          final target = control(id).hitTestable();
          expect(target, findsOneWidget);
          await tester.tap(target);
          await wait(settleMs);
          periods.add(('$run/$action', start, Timeline.now));
        }

        Future<void> playAt(int cell, String action) async {
          await press('hand-0', 'select');
          await press('cell-$cell', 'target');
          await press('play-self', action, 680);
        }

        await playAt(1, 'place');
        await playAt(6, 'place');
        await playAt(4, 'warp');
        await press('echo', 'echo_preview');
        await press('echo', 'echo', 680);
        await press('enemy-preview', 'enemy_preview');
        await press('pass', 'enemy_turn', 680);
        expect(find.text('第 2 回合'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
      await wait(1100);
    } finally {
      binding.removeTimingsCallback(collect);
    }

    final samples = <String, List<FrameTiming>>{};
    final gaps = <String, List<int>>{};
    for (final (action, start, end) in periods) {
      final captured = frames.where((frame) {
        final time = frame.timestampInMicroseconds(FramePhase.vsyncStart);
        return start <= time && time < end;
      }).toList();
      (samples[action] ??= []).addAll(captured);
      final timestamps =
          captured
              .map((f) => f.timestampInMicroseconds(FramePhase.vsyncStart))
              .toSet()
              .toList()
            ..sort();
      (gaps[action] ??= []).addAll([
        for (var i = 1; i < timestamps.length; i++)
          timestamps[i] - timestamps[i - 1],
      ]);
    }
    expect(samples.values.every((frames) => frames.isNotEmpty), isTrue);
    final timing = {
      'display': displays,
      for (final run in displays.keys)
        run: _summary(
          samples.entries
              .where((e) => e.key.startsWith('$run/'))
              .expand((e) => e.value),
        ),
      'actions': {
        for (final entry in samples.entries)
          entry.key: {
            ..._summary(entry.value),
            'vsync_gap_us': _percentiles(gaps[entry.key]!),
          },
      },
    };
    binding.reportData = timing;
    for (final key in ['display', 'cold', 'warm']) {
      debugPrint('Descent performance $key ${jsonEncode(timing[key])}');
    }
    for (final entry in (timing['actions']! as Map).entries) {
      debugPrint('Descent performance ${entry.key} ${jsonEncode(entry.value)}');
    }
  });
}

Map<String, Object> _summary(Iterable<FrameTiming> frames) => {
  'frames': frames.length,
  'build_us': _percentiles(frames.map((f) => f.buildDuration.inMicroseconds)),
  'raster_us': _percentiles(frames.map((f) => f.rasterDuration.inMicroseconds)),
};

Map<String, int> _percentiles(Iterable<int> source) {
  final values = source.toList()..sort();
  if (values.isEmpty) return {};
  return {
    for (final percentile in [50, 95, 99])
      'p$percentile': values[(values.length * percentile / 100).ceil() - 1],
    'max': values.last,
  };
}

class _BenchmarkStore extends SharedPreferencesAsync {
  @override
  Future<bool?> getBool(String key) async => true;

  @override
  Future<String?> getString(String key) async =>
      key == DescentArchive.key ? '[42,0,[[0,1,255]]]' : null;

  @override
  Future<void> setString(String key, String value) async {}
}
