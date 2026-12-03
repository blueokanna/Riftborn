import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:riftborn/descent/campaign.dart';
import 'package:riftborn/main.dart';
import 'package:riftborn/src/rust/api/descent.dart';
import 'package:riftborn/src/rust/frb_generated.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fracture_test.dart' show press, waitFor;

Finder key(String name) => find.byKey(ValueKey(name));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!RustLib.instance.initialized) await RustLib.init();
  });

  testWidgets('Endless opens the next sector checkpoint on a narrow display', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = _MemoryStore();
    const storageKey = 'riftborn.descent.endless';
    await tester.pumpWidget(Riftborn(store: store));
    await waitFor(tester, () => key('descent-endless').evaluate().isNotEmpty);
    await press(tester, key('descent-endless'));
    await press(tester, key('descent-kit-confirm'));
    await waitFor(tester, () => find.text('第 1 井区').evaluate().isNotEmpty);
    expect(find.text('深度 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await store.setString(
      storageKey,
      '["endless-v1",42,0,[],0,[2,23,[0,0,1,1,2,3,4,5,6,135],[1],4,3]]',
    );
    await tester.pumpWidget(Riftborn(store: store));
    await waitFor(tester, () => find.text('继续下潜 · 深度 6').evaluate().isNotEmpty);
    await press(tester, key('descent-endless'));
    expect(find.text('第 2 井区'), findsOneWidget);
    await press(tester, key('descent-travel'));
    expect(key('descent-overload'), findsOneWidget);
    expect(find.text('第 1 回合'), findsOneWidget);
    await press(tester, key('descent-pass'));
    final resumed = await DescentArchive(
      store,
      storageKey: storageKey,
      endless: true,
    ).restore();
    expect(resumed?.view.sector, 2);
    expect(resumed?.view.round, 2);
    expect(resumed?.view.relics, [1]);
    resumed?.dispose();
    expect(await store.getString(DescentArchive.key), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Desktop previews a two-gate combo and its foldback, then restores both',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1264, 681);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final store = _MemoryStore();
      await tester.pumpWidget(Riftborn(store: store));
      await waitFor(tester, () => key('descent-new').evaluate().isNotEmpty);
      await press(tester, key('descent-new'));
      expect(find.text('选择下井装备'), findsOneWidget);
      await press(tester, key('descent-kit-confirm'));
      await waitFor(tester, () => key('descent-travel').evaluate().isNotEmpty);
      expect(find.text('下井路线'), findsOneWidget);
      expect(find.text('初始阵型'), findsOneWidget);
      expect(find.byTooltip('灰烬炮手 · 10 生命'), findsOneWidget);
      await press(tester, key('descent-travel'));
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(key('descent-hand-0')));
      addTearDown(mouse.removePointer);

      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pumpAndSettle();
      await mousePress(tester, mouse, key('descent-cell-1'));
      await press(tester, key('descent-hand-0'));
      await mousePress(tester, mouse, key('descent-cell-6'));
      await press(tester, key('descent-hand-0'));
      await mouse.moveTo(tester.getCenter(key('descent-cell-4')));
      await tester.pumpAndSettle();
      expect(find.text('导流 · +1 能量').hitTestable(), findsOneWidget);
      await mousePress(tester, mouse, key('descent-cell-4'));
      final copy = await DescentArchive(store).restore();
      expect(copy?.view.energy, 3);
      expect(copy?.view.enemies.first.cell, 6);
      expect(copy?.view.enemies.first.hp, 5);
      copy?.dispose();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.pumpAndSettle();
      expect(find.text('折返预演 · 横波'), findsOneWidget);
      expect(find.text('本轮生命损失 · 0 → 0'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('折返预演 · 横波'), findsNothing);
      await press(tester, key('descent-echo'));
      await press(tester, key('descent-echo'));
      final echoed = await DescentArchive(store).restore();
      expect(echoed?.view.echoUses, 1);
      expect(echoed?.view.energy, 2);
      expect(echoed?.view.enemies.first.cell, 1);
      expect(echoed?.view.enemies.first.hp, 2);
      echoed?.dispose();

      await press(tester, find.byTooltip('返回标题'));
      await press(tester, key('descent-resume'));
      expect(find.text('采场追猎'), findsOneWidget);
      expect(find.text('2/9'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(Riftborn(store: store));
      await waitFor(tester, () => key('descent-resume').evaluate().isNotEmpty);
      await press(tester, key('descent-resume'));
      expect(find.text('2/9'), findsWidgets);
      await press(tester, find.byTooltip('返回标题'));
      await press(tester, find.text('经典裂纹与联机'));
      expect(find.text('同屏对决'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Small viewport can open the route, view intents, and end a turn',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final store = _MemoryStore();
      final setup = await DescentArchive(store).create(1, seed: 42);
      expect(setup.apply(DescentCommand.travel, 1), isTrue);
      setup.dispose();
      await tester.pumpWidget(Riftborn(store: store));
      await waitFor(tester, () => key('descent-resume').evaluate().isNotEmpty);
      await press(tester, key('descent-resume'));
      expect(find.text('第 1 回合'), findsOneWidget);
      await press(tester, key('descent-cell-4'));
      expect(find.text('钩足猎犬'), findsOneWidget);
      await press(tester, find.text('关闭'));
      await press(tester, key('descent-hand-0'));
      await press(tester, key('descent-cell-1'));
      expect(key('descent-play-self').hitTestable(), findsOneWidget);
      final before = await DescentArchive(store).restore();
      expect(before?.view.gateA, noCell);
      before?.dispose();
      await press(tester, key('descent-play-self'));
      final after = await DescentArchive(store).restore();
      expect(after?.view.gateA, 1);
      after?.dispose();
      await press(tester, key('descent-enemy-preview'));
      expect(find.text('敌方行动预演'), findsOneWidget);
      await press(tester, key('descent-pass'));
      expect(find.text('第 2 回合'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Phone foldback and daily challenges keep separate saves', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = _MemoryStore();
    await store.setString(
      DescentArchive.key,
      '[42,0,[[0,1,255],[1,0,1],[1,0,6],[1,0,4]]]',
    );
    await tester.pumpWidget(Riftborn(store: store));
    await waitFor(tester, () => key('descent-resume').evaluate().isNotEmpty);
    await press(tester, key('descent-resume'));
    await press(tester, key('descent-echo'));
    expect(find.text('确认折返 · 1 能量').hitTestable(), findsOneWidget);
    await press(tester, key('descent-echo'));
    await press(tester, find.byTooltip('返回标题'));
    await press(tester, key('descent-daily'));
    expect(find.textContaining(' UTC'), findsOneWidget);
    await press(tester, key('descent-daily-confirm'));
    await tester.pumpAndSettle();
    expect(key('descent-travel'), findsOneWidget);
    final main = await DescentArchive(store).restore();
    final daily = await DescentArchive(
      store,
      storageKey: 'riftborn.descent.daily',
    ).restore();
    final shift = DailyShift(DateTime.now());
    expect(main?.view.seed, 42);
    expect(main?.view.echoUses, 1);
    expect(daily?.view.seed, shift.seed);
    expect(daily?.view.echo, shift.echo);
    expect(daily?.view.kit, shift.kit);
    main?.dispose();
    daily?.dispose();
    await press(tester, find.byTooltip('返回标题'));
    await press(tester, key('descent-daily'));
    expect(key('descent-travel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tactical drills finish, retry and leave the expedition intact', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = _MemoryStore();
    const save = '[42,0,[[0,1,255]]]';
    await store.setString(DescentArchive.key, save);
    await tester.pumpWidget(Riftborn(store: store));
    await waitFor(tester, () => key('descent-resume').evaluate().isNotEmpty);
    await press(tester, key('descent-practice'));
    await press(tester, key('descent-drill-1'));
    await press(tester, key('descent-pass'));
    expect(find.text('未达成目标'), findsOneWidget);
    await press(tester, find.text('再试一次'));

    await press(tester, key('descent-hand-0'));
    await press(tester, key('descent-cell-4'));
    await press(tester, key('descent-play-self'));
    await press(tester, key('descent-echo'));
    await press(tester, key('descent-echo'));
    expect(find.text('达成目标'), findsOneWidget);
    await press(tester, find.text('返回演练'));
    await press(tester, key('descent-drill-2'));
    await press(tester, key('descent-hand-0'));
    await press(tester, key('descent-cell-1'));
    await press(tester, key('descent-play-self'));
    await press(tester, key('descent-echo'));
    expect(
      find.textContaining(RegExp(r'本轮生命损失 · [1-9]\d* → 0')),
      findsOneWidget,
    );
    await press(tester, key('descent-echo'));
    await press(tester, key('descent-pass'));
    await waitFor(tester, () => find.text('达成目标').evaluate().isNotEmpty);
    expect(find.text('达成目标'), findsOneWidget);
    await press(tester, find.text('返回演练'));
    await press(tester, key('descent-drill-3'));
    await press(tester, key('descent-hand-0'));
    await press(tester, key('descent-cell-4'));
    expect(find.text('此操作可结束战斗'), findsOneWidget);
    await press(tester, key('descent-play-self'));
    await waitFor(tester, () => find.text('达成目标').evaluate().isNotEmpty);
    expect(await store.getString(DescentArchive.key), save);
    expect(await store.getString('riftborn.descent.daily'), isNull);
    expect(tester.takeException(), isNull);
  });
}

Future<void> mousePress(
  WidgetTester tester,
  TestGesture mouse,
  Finder target,
) async {
  final position = tester.getCenter(target);
  await mouse.moveTo(position);
  await mouse.down(position);
  await mouse.up();
  await tester.pumpAndSettle();
}

class _MemoryStore extends SharedPreferencesAsync {
  final _values = <String, String>{};

  @override
  Future<bool?> getBool(String key) async => _values[key] == 'true';

  @override
  Future<void> setBool(String key, bool value) async {
    _values[key] = '$value';
  }

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }
}
