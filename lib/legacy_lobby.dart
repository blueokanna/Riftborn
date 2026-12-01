import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'duel/journal.dart';
import 'duel/prints.dart';
import 'duel/studio.dart';
import 'duel/table.dart';
import 'render/fold_atlas.dart';
import 'src/rust/api/duel.dart';
import 'src/rust/frb_generated.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Riftborn());
}

class Riftborn extends StatelessWidget {
  const Riftborn({super.key, this.store});
  final SharedPreferencesAsync? store;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '隙生 · Riftborn',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: night,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: brass,
            brightness: Brightness.dark,
            dynamicSchemeVariant: DynamicSchemeVariant.expressive,
          ).copyWith(
            primary: brass,
            onPrimary: night,
            secondary: teal,
            surface: panel,
            onSurface: parchment,
            surfaceContainer: panel,
            outline: edge,
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: night,
        foregroundColor: parchment,
        surfaceTintColor: Colors.transparent,
      ),
      fontFamilyFallback: const [
        'Microsoft YaHei',
        'PingFang SC',
        'Noto Sans CJK SC',
      ],
      textTheme: const TextTheme(bodyMedium: TextStyle(color: parchment)),
    ),
    home: _Lobby(store: store),
  );
}

class _Lobby extends StatefulWidget {
  const _Lobby({this.store});
  final SharedPreferencesAsync? store;
  @override
  State<_Lobby> createState() => _LobbyState();
}

class _LobbyState extends State<_Lobby> {
  final _decks = [0, 1];
  late final _journal = DuelJournal(widget.store ?? SharedPreferencesAsync());
  List<CardPrint>? _cards;
  DuelSession? _session;
  FoldAtlas? _foil;
  bool _initialised = false,
      _solo = true,
      _error = false,
      _restoreFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      if (!_initialised) {
        if (!RustLib.instance.initialized) await RustLib.init();
        _initialised = true;
      }
      final cards = duelCatalog();
      DuelSession? restored;
      try {
        restored = await _journal.restore();
      } catch (error) {
        debugPrint('Duel restore failed: $error');
        _restoreFailed = true;
      }
      if (!mounted) {
        restored?.dispose();
        return;
      }
      setState(() {
        _cards = cards;
        _session = restored;
      });
      final foil = await bakeFoil();
      if (!mounted) {
        foil?.image.dispose();
        return;
      }
      setState(() => _foil = foil);
    } catch (error, trace) {
      debugPrintStack(label: 'Riftborn startup: $error', stackTrace: trace);
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _session?.dispose();
    _foil?.image.dispose();
    super.dispose();
  }

  bool get _inProgress =>
      _session != null && _session!.engine.view().phase != DuelPhase.ended;

  Future<void> _open({required bool fresh}) async {
    if (fresh && _inProgress) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('开始新局？'),
          content: const Text('当前对局的进度会被新局替换。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('开始新局'),
            ),
          ],
        ),
      );
      if (!mounted || replace != true) return;
    }
    if (fresh) {
      _session?.dispose();
      _session = _journal.create(_solo, _decks[0], _decks[1]);
      _restoreFailed = false;
    }
    final session = _session;
    if (session == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            DuelTable(session: session, cards: _cards!, foil: _foil),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cards = _cards;
    if (cards == null) {
      return Scaffold(
        body: Center(
          child: _error
              ? FilledButton(
                  onPressed: () {
                    setState(() => _error = false);
                    _load();
                  },
                  child: const Text('规则引擎加载失败，重试'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1140),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Image(
                          image: riftbornMark,
                          width: 51,
                          height: 51,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '隙生',
                          style: TextStyle(
                            fontSize: 28,
                            letterSpacing: 3,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '牌谱',
                        onPressed: () => showCatalog(context, cards, _foil),
                        icon: const Icon(Icons.style_outlined),
                      ),
                      IconButton(
                        tooltip: '规则',
                        onPressed: () => showRules(context),
                        icon: const Icon(Icons.help_outline_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, bounds) {
                      final wide = bounds.maxWidth > 780;
                      final hero = _banner(wide);
                      final controls = _controls();
                      return wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 6, child: hero),
                                const SizedBox(width: 18),
                                Expanded(flex: 5, child: controls),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                hero,
                                const SizedBox(height: 15),
                                controls,
                              ],
                            );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _banner(bool wide) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: edge),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: wide ? 290 : 160,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: PrintArt(4)),
                  Expanded(child: PrintArt(0)),
                  Expanded(child: PrintArt(16)),
                ],
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x001c2134), panel],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                bottom: 9,
                child: Text(
                  '五拍之间',
                  style: TextStyle(
                    fontSize: wide ? 43 : 31,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 3, 18, 17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '把敌人的一拍，变成你的两次机会。',
                style: TextStyle(fontSize: 15, color: dim),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _example('摆钟', teal),
                  _example('敌方行动', brass),
                  _example('断弦', coral),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _example(String name, Color color) => Expanded(
    child: Container(
      margin: const EdgeInsets.only(right: 5),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
      decoration: BoxDecoration(
        color: night,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: .45)),
      ),
      child: Text(
        name,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );

  Widget _controls() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(
            value: true,
            icon: Icon(Icons.explore_outlined),
            label: Text('单人远征'),
          ),
          ButtonSegment(
            value: false,
            icon: Icon(Icons.people_outline_rounded),
            label: Text('本地对决'),
          ),
        ],
        selected: {_solo},
        onSelectionChanged: (choice) => setState(() => _solo = choice.first),
      ),
      const SizedBox(height: 10),
      Text(
        _solo ? '四场战斗。读出意图，战后换牌或休整。' : '同屏轮流暗排。双方锁定后揭牌。',
        style: const TextStyle(color: dim),
      ),
      const SizedBox(height: 14),
      _choose(0),
      if (!_solo) ...[const SizedBox(height: 10), _choose(1)],
      if (_restoreFailed)
        const Padding(
          padding: EdgeInsets.only(top: 10),
          child: Text('上局存档读取失败，可以开始新局。'),
        ),
      const SizedBox(height: 14),
      if (_inProgress) ...[
        FilledButton.icon(
          key: const ValueKey('resume'),
          onPressed: () => _open(fresh: false),
          icon: const Icon(Icons.play_arrow),
          label: const Text('继续上局'),
        ),
        OutlinedButton(
          onPressed: () => _open(fresh: true),
          child: Text(_solo ? '另开远征' : '另开对决'),
        ),
      ] else
        FilledButton.icon(
          key: const ValueKey('start'),
          onPressed: () => _open(fresh: true),
          icon: const Icon(Icons.play_arrow),
          label: Text(_solo ? '开始远征' : '开始对决'),
        ),
    ],
  );

  Widget _choose(int seat) {
    final chosen = _decks[seat];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _solo ? '起始牌组' : '${seat == 0 ? '青弦' : '赤弦'}的牌组',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < deckNames.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Material(
                    clipBehavior: Clip.antiAlias,
                    color: panel,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: i == chosen ? brass : edge),
                    ),
                    child: InkWell(
                      onTap: () => setState(() => _decks[seat] = i),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 46,
                            width: double.infinity,
                            child: PrintArt(deckCovers[i]),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              deckNames[i],
                              style: TextStyle(
                                color: i == chosen ? brass : dim,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          deckNotes[chosen],
          style: const TextStyle(fontSize: 12, color: dim),
        ),
      ],
    );
  }
}
