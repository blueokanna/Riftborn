import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'battle/lobby.dart';
import 'descent/style.dart';
import 'descent/title.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Riftborn());
}

class Riftborn extends StatelessWidget {
  const Riftborn({super.key, this.store, this.classic = false});
  final SharedPreferencesAsync? store;
  final bool classic;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '隙生 · Riftborn',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: soot,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: jade,
            brightness: Brightness.dark,
            dynamicSchemeVariant: DynamicSchemeVariant.expressive,
          ).copyWith(
            primary: jade,
            onPrimary: soot,
            surface: iron,
            onSurface: chalk,
            surfaceContainer: iron,
            outline: edge,
            secondary: copper,
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: soot,
        foregroundColor: chalk,
        surfaceTintColor: Colors.transparent,
      ),
      fontFamilyFallback: const [
        'Microsoft YaHei',
        'PingFang SC',
        'Noto Sans CJK SC',
      ],
    ),
    home: classic ? BattleLobby(store: store) : DescentTitle(store: store),
  );
}
