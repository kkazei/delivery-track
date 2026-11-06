import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light / dark / system theme and Material You wallpaper colors, both
/// remembered with shared_preferences.
class ThemeService {
  ThemeService(this._prefs)
      : mode = ValueNotifier(_decode(_prefs.getString(_modeKey))),
        useDynamicColor = ValueNotifier(_prefs.getBool(_dynamicKey) ?? true);

  static const _modeKey = 'theme_mode';
  static const _dynamicKey = 'dynamic_color';

  /// Brand color, used when wallpaper colors are off or unavailable
  /// (Android 11 and older).
  static const seed = Color(0xFF00796B);

  final SharedPreferences _prefs;
  final ValueNotifier<ThemeMode> mode;
  final ValueNotifier<bool> useDynamicColor;

  Future<void> setMode(ThemeMode value) async {
    mode.value = value;
    await _prefs.setString(_modeKey, value.name);
  }

  /// The wallpaper's main color (Android 12+), or null when unavailable.
  Color? wallpaperColor;

  /// Reads the wallpaper color once at startup. Never throws.
  Future<void> loadWallpaperColor() async {
    try {
      final palette = await DynamicColorPlugin.getCorePalette();
      if (palette != null) wallpaperColor = Color(palette.primary.get(40));
    } catch (_) {
      wallpaperColor = null;
    }
  }

  Future<void> setUseDynamicColor(bool value) async {
    useDynamicColor.value = value;
    await _prefs.setBool(_dynamicKey, value);
  }

  static ThemeMode _decode(String? stored) => ThemeMode.values
      .firstWhere((m) => m.name == stored, orElse: () => ThemeMode.system);

  /// Builds a full Material 3 theme seeded from the wallpaper color when
  /// given, otherwise from the brand color.
  static ThemeData build(Brightness brightness, {Color? wallpaperColor}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: wallpaperColor ?? seed,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
