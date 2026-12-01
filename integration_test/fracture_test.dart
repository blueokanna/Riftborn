import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart' show kProfileMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:riftborn/battle/lan_match.dart';
import 'package:riftborn/battle/match.dart';
import 'package:riftborn/battle/presentation.dart';
import 'package:riftborn/duel/prints.dart' show riftbornMark;
import 'package:riftborn/main.dart';
import 'package:riftborn/src/rust/api/battle.dart' show battleCatalog;
import 'package:riftborn/src/rust/frb_generated.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!RustLib.instance.initialized) await RustLib.init();
  });

  testWidgets('The logo and all new battle illustrations and arenas decode', (
    tester,
  ) async {
    final cards = battleCatalog();
    expect(cards, hasLength(18));
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    for (final (name, image) in <(String, ImageProvider<Object>)>[
      ('Riftborn logo', riftbornMark),
      for (final (id, card) in cards.indexed)
        (card.name, BattleArt.imageFor(id)),
      ('Citadel', const AssetImage('assets/expedition/citadel.webp')),
      for (var stage = 0; stage < 4; stage++)
        (arenaNames[stage], AssetImage('assets/expedition/arena-$stage.webp')),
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
    'Phone layout chains a fold and echo, blocks the scar and restores',
    (tester) async {
      if (Platform.isWindows) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 640);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      }
      final store = _TestStorage();
      await store.remove(BattleArchive(store).key(true));
      await tester.pumpWidget(Riftborn(store: store, classic: true));
      await tester.pumpAndSettle();
      await press(tester, find.text('开始远征'));
      await waitFor(tester, () => find.text('裂纹在中点').evaluate().isNotEmpty);
      expect(find.text('裂纹在中点'), findsOneWidget);
      await press(tester, find.byKey(const ValueKey('battle-hand-0')));
      expect(find.textContaining('撞中折点 5 点').hitTestable(), findsOneWidget);
      expect(find.text('24 / 24'), findsOneWidget);
      final play = find.byKey(const ValueKey('play-selected'));
      expect(play.hitTestable(), findsOneWidget);
      expect(
        find.byKey(const ValueKey('choose-fold')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('pass-turn')).hitTestable(),
        findsOneWidget,
      );
      final frames = <FrameTiming>[];
      if (kProfileMode) tester.binding.addTimingsCallback(frames.addAll);
      try {
        await tester.tap(play);
        await tester.pumpAndSettle();
        await waitFor(
          tester,
          () => find.text('能量 2 / 3').evaluate().isNotEmpty,
        );
        expect(find.text('能量 2 / 3'), findsOneWidget);
        await waitFor(tester, () => find.text('19 / 24').evaluate().isNotEmpty);
        expect(find.text('裂纹在中点'), findsOneWidget);
        expect(find.text('场上没有折点'), findsOneWidget);
        if (kProfileMode) await tester.pump(const Duration(milliseconds: 1100));
      } finally {
        if (kProfileMode) tester.binding.removeTimingsCallback(frames.addAll);
      }
      if (frames.isNotEmpty) {
        final binding = tester.binding as IntegrationTestWidgetsFlutterBinding;
        binding.reportData ??= {};
        binding.reportData!['opening_animation'] = {
          'frames': frames.length,
          'build_us': frames
              .map((frame) => frame.buildDuration.inMicroseconds)
              .toList(),
          'raster_us': frames
              .map((frame) => frame.rasterDuration.inMicroseconds)
              .toList(),
        };
        debugPrint('Opening animation ${jsonEncode(binding.reportData)}');
      }
      expect(find.text('19 / 24'), findsOneWidget);
      expect(find.text('裂纹在中点'), findsOneWidget);
      expect(find.text('回响偏向剥声人 3 格'), findsOneWidget);
      if (Platform.isWindows) {
        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.pumpAndSettle();
      } else {
        await press(tester, find.byKey(const ValueKey('battle-hand-0')));
      }
      expect(find.textContaining('引爆回响 3 点').hitTestable(), findsOneWidget);
      expect(find.textContaining('回收 1 能量').hitTestable(), findsOneWidget);
      expect(play.hitTestable(), findsOneWidget);
      if (Platform.isWindows) {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      } else {
        await press(tester, play);
      }
      await waitFor(tester, () => find.text('16 / 24').evaluate().isNotEmpty);
      expect(find.text('能量 2 / 3'), findsOneWidget);
      expect(find.text('裂纹偏向剥声人 3 格'), findsOneWidget);
      expect(find.text('回响偏向剥声人 3 格'), findsNothing);
      await press(tester, find.byKey(const ValueKey('choose-fold')));
      final scar = find.byKey(const ValueKey('fold-slot-4'));
      expect(tester.widget<InkWell>(scar).onTap, isNull);
      final socket = find.byKey(const ValueKey('fold-slot-5'));
      expect(socket.hitTestable(), findsOneWidget);
      await tester.tap(socket);
      await tester.pumpAndSettle();
      expect(find.text('折点偏向剥声人 6 格').hitTestable(), findsOneWidget);
      expect(play.hitTestable(), findsOneWidget);
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(find.text('折点偏向剥声人 6 格'), findsOneWidget);
      expect(find.text('能量 1 / 3'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(Riftborn(store: store, classic: true));
      await tester.pumpAndSettle();
      await press(tester, find.text('继续对局'));
      expect(find.text('16 / 24'), findsOneWidget);
      expect(find.text('折点偏向剥声人 6 格'), findsOneWidget);
      await press(tester, find.byKey(const ValueKey('pass-turn')));
      await waitFor(tester, () => find.text('剥声人的回合').evaluate().isNotEmpty);
      await waitFor(tester, () => find.text('你的回合').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.text('你的回合'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await store.remove(BattleArchive(store).key(true));
    },
  );

  testWidgets('Shared-device handoff hides both hands during every transfer', (
    tester,
  ) async {
    final store = _TestStorage();
    await store.remove(BattleArchive(store).key(false));
    await tester.pumpWidget(Riftborn(store: store, classic: true));
    await tester.pumpAndSettle();
    await press(tester, find.text('同屏对决'));
    await press(tester, find.text('开始对决'));
    await waitFor(tester, () => find.text('查看我的手牌').evaluate().isNotEmpty);
    final first = tester.widget<Text>(find.textContaining('轮到')).data!;
    final firstHand = find.byKey(const ValueKey('battle-hand-0'));
    expect(firstHand, findsNothing);
    await press(tester, find.text('查看我的手牌'));
    expect(firstHand, findsOneWidget);
    await press(tester, find.byKey(const ValueKey('pass-turn')));
    await waitFor(tester, () => find.text('查看我的手牌').evaluate().isNotEmpty);
    expect(firstHand, findsNothing);
    final second = tester.widget<Text>(find.textContaining('轮到')).data!;
    expect(second, isNot(first));
    await press(tester, find.text('查看我的手牌'));
    expect(firstHand, findsOneWidget);
    expect(tester.takeException(), isNull);
    await store.remove(BattleArchive(store).key(false));
  });

  testWidgets(
    'TLS room pairs, validates turns and syncs public updates without internet',
    (tester) async {
      await tester.runAsync(() async {
        final room = await LocalRoom.open(
          0,
          bind: InternetAddress.loopbackIPv4,
        );
        HostBattle? host;
        GuestBattle? guest;
        try {
          final invitation = LocalInvite.parse(
            room.invite(InternetAddress.loopbackIPv4).code,
          );
          expect(
            () =>
                LocalInvite.parse(invitation.code.replaceFirst('RB4-', 'RB3-')),
            throwsFormatException,
          );
          final bad = LocalInvite(invitation.address, invitation.port, [
            invitation.fingerprint.first ^ 1,
            ...invitation.fingerprint.skip(1),
          ], invitation.secret);
          await expectLater(
            GuestBattle.join(bad, 1),
            throwsA(isA<HandshakeException>()),
          );
          final wrongToken = LocalInvite(
            invitation.address,
            invitation.port,
            invitation.fingerprint,
            [invitation.secret.first ^ 1, ...invitation.secret.skip(1)],
          );
          await expectLater(
            GuestBattle.join(wrongToken, 1),
            throwsA(isA<SocketException>()),
          );
          guest = await GuestBattle.join(invitation, 2);
          host = await room.ready;
          expect(host, isNotNull);
          final server = host!;
          final client = guest;
          expect(server.ownsTurn, !client.ownsTurn);
          final active = server.ownsTurn ? server : client;
          final passive = server.ownsTurn ? client : server;
          expect(passive.view.hand, isEmpty);
          expect(await passive.issue(BattleCommand.pass), isFalse);
          final foldSlot = active.seat == 0 ? 4 : 2;
          final placement = await active.preview(BattleCommand.fold, foldSlot);
          expect(placement?.fold, active.seat == 0 ? 3 : -3);
          expect(passive.view.fold, noPosition);
          expect(await active.issue(BattleCommand.fold, foldSlot), isTrue);
          await settleRevision(passive, 1);
          expect(passive.view.fold, placement!.fold);
          final previews = await Future.wait([
            for (final (slot, _) in active.view.hand.indexed)
              active.preview(BattleCommand.play, slot),
          ]);
          final hitSlot = previews.indexWhere(
            (view) => (view?.strike ?? 0) > 0,
          );
          expect(hitSlot, isNonNegative);
          final forecast = previews[hitSlot]!;
          expect(await active.issue(BattleCommand.play, hitSlot), isTrue);
          await settleRevision(passive, 2);
          expect(passive.view.pressure, forecast.pressure);
          expect(passive.view.hp, orderedEquals(forecast.hp));
          expect(passive.view.tip, forecast.tip);
          expect(passive.view.strike, forecast.strike);
          expect(passive.view.scar, placement.fold);
          expect(passive.view.echo, isTrue);
          expect(passive.view.echoRefundUsed, forecast.echoRefundUsed);
          expect(passive.view.fold, noPosition);
          expect(passive.view.hand, isEmpty);
          expect(await active.issue(BattleCommand.pass), isTrue);
          await settleRevision(passive, 3);
          expect(passive.view.hand, hasLength(5));
          expect(active.view.hand, isEmpty);
          expect(await passive.issue(BattleCommand.play), isTrue);
          await settleRevision(active, 4);
          expect(active.lastMove?.actor, passive.seat);
          final disconnected = expectLater(
            Stream<void>.periodic(const Duration(milliseconds: 20))
                .firstWhere((_) => server.disconnected)
                .timeout(const Duration(seconds: 3)),
            completes,
          );
          client.dispose();
          guest = null;
          await disconnected;
          expect(await server.issue(BattleCommand.pass), isFalse);
        } finally {
          room.close();
          guest?.dispose();
          host?.dispose();
        }
      });
    },
  );
}

class _TestStorage extends SharedPreferencesAsync {
  String _scoped(String key) => 'riftborn.integration.$key';

  @override
  Future<String?> getString(String key) => super.getString(_scoped(key));

  @override
  Future<void> setString(String key, String value) =>
      super.setString(_scoped(key), value);

  @override
  Future<void> remove(String key) => super.remove(_scoped(key));
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
  final until = DateTime.now().add(const Duration(seconds: 35));
  while (!condition() && DateTime.now().isBefore(until)) {
    await tester.pump(const Duration(milliseconds: 80));
  }
  expect(condition(), isTrue);
  await tester.pumpAndSettle();
}

Future<void> settleRevision(BattleMatch match, int revision) async {
  final until = DateTime.now().add(const Duration(seconds: 3));
  while (match.view.revision < revision && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(match.view.revision, revision);
}
