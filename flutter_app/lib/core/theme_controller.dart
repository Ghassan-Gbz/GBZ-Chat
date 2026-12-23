import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<String, Color> accents = {
  'Violet': Color(0xFF7C5CFF),
  'Emerald': Color(0xFF10B981),
  'Sky': Color(0xFF0EA5E9),
  'Rose': Color(0xFFF43F5E),
  'Amber': Color(0xFFD97706),
};

class ThemeController extends ChangeNotifier {
  ThemeMode mode = ThemeMode.dark; // dark is the default
  String accentName = 'Violet';
  Color get accent => accents[accentName] ?? accents['Violet']!;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    mode = p.getString('theme') == 'light' ? ThemeMode.light : ThemeMode.dark;
    accentName = p.getString('accent') ?? 'Violet';
  }

  Future<void> setMode(ThemeMode m) async {
    mode = m;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString('theme', m == ThemeMode.light ? 'light' : 'dark');
  }

  Future<void> setAccent(String name) async {
    accentName = name;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString('accent', name);
  }
}

final ThemeController themeController = ThemeController();

ThemeData buildTheme(Brightness b, Color accent) {
  final dark = b == Brightness.dark;
  final surface = dark ? const Color(0xFF121826) : Colors.white;
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: b).copyWith(primary: accent, surface: surface);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF0B0F17) : const Color(0xFFF1F4FA),
    appBarTheme: AppBarTheme(backgroundColor: surface, elevation: 0, scrolledUnderElevation: 0),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: surface, indicatorColor: accent.withValues(alpha: .18)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1A2233) : const Color(0xFFEEF1F8),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(vertical: 14)),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: ZoomPageTransitionsBuilder()}),
  );
}
