import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:capy_ui/capy_ui.dart';

/// The one place that decides which theme the app wears.
///
/// The v2 journey picks from the whole [AppThemeId] catalogue. [themeMode] is
/// derived from the chosen theme's brightness, so callers that only need to
/// know "dark or light" — `MaterialApp.themeMode`, the settings backup — keep
/// working without knowing the catalogue exists.
///
/// With [autoEnabled] the theme follows the head unit's own day/night setting:
/// a dark system picks [nightThemeId], a light one picks [dayThemeId].
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  /// The pre-catalogue key. Still read, so an existing install keeps the
  /// theme it was left on, and still written, so a downgrade finds it.
  static const _themeModeKey = 'theme_mode';

  static const _themeIdKey = 'theme_id';

  static const _launchBgColorKey = 'launch_bg_color';

  static const _autoKey = 'theme_auto';
  static const _dayIdKey = 'theme_day_id';
  static const _nightIdKey = 'theme_night_id';

  AppThemeId _themeId = AppThemeId.dark;

  bool _autoEnabled = false;
  AppThemeId _dayId = AppThemeId.daylight;
  AppThemeId _nightId = AppThemeId.nordic;
  Brightness _systemBrightness = Brightness.dark;

  AppThemeId get themeId => _themeId;

  AppThemeSpec get spec => appThemeSpec(_themeId);

  ThemeMode get themeMode => spec.isDark ? ThemeMode.dark : ThemeMode.light;

  bool get isDark => spec.isDark;

  bool get autoEnabled => _autoEnabled;

  AppThemeId get dayThemeId => _dayId;

  AppThemeId get nightThemeId => _nightId;

  /// What the system says right now. Shown in Settings so the reader can see
  /// whether the head unit really reports its day/night change.
  Brightness get systemBrightness => _systemBrightness;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = appThemeIdFromName(prefs.getString(_themeIdKey));
    _themeId = stored ?? _themeIdFromMode(prefs.getString(_themeModeKey));
    _autoEnabled = prefs.getBool(_autoKey) ?? false;
    _dayId = appThemeIdFromName(prefs.getString(_dayIdKey)) ?? _dayId;
    _nightId = appThemeIdFromName(prefs.getString(_nightIdKey)) ?? _nightId;
    _systemBrightness = ui.PlatformDispatcher.instance.platformBrightness;
    if (_autoEnabled) _themeId = _autoTheme();
    await prefs.setString(_launchBgColorKey, appThemeCanvasHex(_themeId));
  }

  Future<void> setThemeId(AppThemeId id) async {
    if (_themeId == id) return;
    _themeId = id;
    notifyListeners();
    await _persistTheme();
  }

  /// Sets the theme by brightness alone. Kept for the settings restore path,
  /// which carries a mode rather than an id.
  Future<void> setThemeMode(ThemeMode mode) =>
      setThemeId(mode == ThemeMode.light ? AppThemeId.light : AppThemeId.dark);

  Future<void> setAutoEnabled(bool value) async {
    if (_autoEnabled == value) return;
    _autoEnabled = value;
    if (value) _themeId = _autoTheme();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoKey, value);
    await _persistTheme();
  }

  Future<void> setDayThemeId(AppThemeId id) async {
    if (_dayId == id) return;
    _dayId = id;
    _applyAutoTheme();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dayIdKey, id.name);
  }

  Future<void> setNightThemeId(AppThemeId id) async {
    if (_nightId == id) return;
    _nightId = id;
    _applyAutoTheme();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nightIdKey, id.name);
  }

  /// Called when the system reports a day/night change.
  void updateSystemBrightness(Brightness brightness) {
    if (_systemBrightness == brightness) return;
    _systemBrightness = brightness;
    _applyAutoTheme();
  }

  AppThemeId _autoTheme() =>
      _systemBrightness == Brightness.dark ? _nightId : _dayId;

  void _applyAutoTheme() {
    if (_autoEnabled) {
      final next = _autoTheme();
      if (next != _themeId) {
        _themeId = next;
        unawaited(_persistTheme());
      }
    }
    notifyListeners();
  }

  Future<void> _persistTheme() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeIdKey, _themeId.name);
    await prefs.setString(_themeModeKey, themeMode.name);
    await prefs.setString(_launchBgColorKey, appThemeCanvasHex(_themeId));
  }

  static AppThemeId _themeIdFromMode(String? name) =>
      name == 'light' ? AppThemeId.light : AppThemeId.dark;
}
