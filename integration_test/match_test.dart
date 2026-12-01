import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:riftborn/duel/journal.dart';
import 'package:riftborn/duel/prints.dart';
import 'package:riftborn/legacy_lobby.dart';
import 'package:riftborn/src/rust/api/duel.dart';
import 'package:riftborn/src/rust/frb_generated.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Storage extends SharedPreferencesAsync {
  final values = <String, String>{};
  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

Finder key(String value) => find.byKey(ValueKey(value));

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(RustLib.init);

  testWidgets('The logo and all 18 card illustrations decode', (tester) async {
    final cards = duelCatalog();
    expect(cards, hasLength(18));
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    for (final (name, image) in [
      ('Riftborn logo', riftbornMark),
      for (var id = 0; id < cards.length; id++)
        (cards[id].name, PrintArt(id).image),
    ]) {
      Object? decodeError;
      await precacheImage(
        image,
        context,
        onError: (error, _) => decodeError = error,
      );
      expect(decodeError, isNull, reason: name);
    }
    await tester.pump();
  });

  testWidgets(
    'Phone layout previews a real gap and restores the finished round',
    (tester) async {
      if (Platform.isWindows) {
        tester.view.physicalSize = const Size(412, 840);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      }

      final store = _Storage();
      store.values[DuelJournal.key] = jsonEncode([true, 0, 1, 42, []]);
      final journal = DuelJournal(store);
      final seeded = (await journal.restore())!;
      final view = seeded.engine.view();
      final cards = duelCatalog();
      final leastExpensive = List.generate(5, (i) => i)
        ..sort(
          (a, b) =>
              cards[view.hand[a]].cost.compareTo(cards[view.hand[b]].cost),
        );
      seeded.dispose();

      await tester.pumpWidget(Riftborn(store: store));
      await tester.pumpAndSettle();
      await tap(tester, key('resume'));
      expect(find.text('敌方意图'), findsOneWidget);
      for (final (slot, index) in [
        (0, leastExpensive[0]),
        (2, leastExpensive[1]),
      ]) {
        await tap(tester, key('hand-$index'));
        await tap(tester, key('beat-${teal.toARGB32()}-$slot'));
      }
      expect(find.text('已形成留隙 · 第 2 拍'), findsOneWidget);
      await tap(tester, find.text('预演五拍'));
      expect(find.textContaining('前隙'), findsAtLeastNWidgets(1));
      await tap(tester, find.text('继续排牌'));
      await tap(tester, key('lock-plan'));
      expect(find.text('结算完成'), findsOneWidget);
      final restored = (await journal.restore())!;
      expect(restored.engine.view().phase, DuelPhase.reveal);
      expect(restored.engine.beats()[1].events.length, 3);
      restored.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Local players hand off a closed screen and reveal simultaneously',
    (tester) async {
      final store = _Storage();
      await tester.pumpWidget(Riftborn(store: store));
      await tester.pumpAndSettle();
      await tap(tester, find.text('本地对决'));
      await tap(tester, key('start'));
      expect(find.text('请交给青弦'), findsOneWidget);
      expect(key('hand-0'), findsNothing);
      await tap(tester, find.text('查看我的手牌'));
      await tap(tester, key('hand-0'));
      await tap(tester, key('beat-${teal.toARGB32()}-0'));
      await tap(tester, key('lock-plan'));
      expect(find.text('请交给赤弦'), findsOneWidget);
      expect(key('hand-0'), findsNothing);
      await tap(tester, find.text('查看我的手牌'));
      expect(find.text('敌方意图'), findsNothing);
      await tap(tester, key('lock-plan'));
      expect(find.text('结算完成'), findsOneWidget);
      await tap(tester, key('advance'));
      expect(find.text('请交给赤弦'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Every Flutter GPU foil tile is visible after Canvas compositing',
    (tester) async {
      final atlas = await bakeFoil();
      if (atlas == null && !const bool.fromEnvironment('REQUIRE_FLUTTER_GPU')) {
        return;
      }
      expect(atlas, isNotNull);
      final image = atlas!.image;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      for (var tile = 0; tile < printColors.length; tile++) {
        final rect = atlas.source(tile);
        canvas.drawImageRect(image, rect, rect, ui.Paint());
      }
      final picture = recorder.endRecording();
      final sampled = await picture.toImage(image.width, image.height);
      try {
        final bytes = (await sampled.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        for (var tile = 0; tile < printColors.length; tile++) {
          final rect = atlas.source(tile);
          var opaque = 0;
          for (var y = rect.top.toInt(); y < rect.bottom; y++) {
            for (var x = rect.left.toInt(); x < rect.right; x++) {
              if (bytes.getUint8((y * image.width + x) * 4 + 3) > 127) opaque++;
            }
          }
          expect(opaque, inInclusiveRange(80, 8000), reason: 'tile $tile');
        }
      } finally {
        sampled.dispose();
        picture.dispose();
        image.dispose();
      }
    },
  );
}
