import 'dart:async';
import 'dart:ui' as ui;

import 'package:capy_ui/capy_ui.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telemetry_core/telemetry_core.dart';

import '../sync/companion_archive.dart';

/// The theme this phone draws with.
///
/// It is kept on this phone only. The account-scope `theme_id` row that used
/// to carry it to the car is no longer read or written: the car and the phone
/// each choose their own theme, and each can follow its own day/night setting.
///
/// With [autoEnabled] the theme follows the phone's own light/dark setting:
/// a dark system picks [nightThemeId], a light one picks [dayThemeId].
///
/// The mode is **not** a second choice. `packages/capy_ui/DESIGN.md` derives
/// it from the chosen theme's brightness: picking `midnight` is picking dark.
class CompanionThemeController extends ChangeNotifier {
  CompanionThemeController(this.archive);

  /// Still held for the one-time carry-over of the old synced row, and for
  /// the other settings that live in the archive. Absent in a test that draws
  /// the screen without a database.
  final CompanionArchive? archive;

  /// The old synced row. Read once, when no local choice exists yet.
  static const String preferenceKey = 'theme_id';
  static const String launchBgColorKey = 'launch_bg_color';

  static const String _localIdKey = 'theme_local_id';
  static const String _autoKey = 'theme_auto';
  static const String _dayIdKey = 'theme_day_id';
  static const String _nightIdKey = 'theme_night_id';

  AppThemeId _themeId = AppThemeId.light;
  bool _autoEnabled = false;
  AppThemeId _dayId = AppThemeId.daylight;
  AppThemeId _nightId = AppThemeId.nordic;
  Brightness _systemBrightness = ui.PlatformDispatcher.instance.platformBrightness;

  AppThemeId get themeId => _themeId;

  bool get autoEnabled => _autoEnabled;

  AppThemeId get dayThemeId => _dayId;

  AppThemeId get nightThemeId => _nightId;

  /// What the system reports right now. Shown in Settings.
  Brightness get systemBrightness => _systemBrightness;

  /// The brightness Material builds against, taken from the theme itself.
  ThemeMode get themeMode =>
      appThemeSpec(_themeId).isDark ? ThemeMode.dark : ThemeMode.light;

  void _syncNativeLaunchColor(AppThemeId id) {
    unawaited(
      SharedPreferences.getInstance()
          .then((prefs) {
            prefs.setString(launchBgColorKey, appThemeCanvasHex(id));
          })
          .catchError((_) {
            // Ignored in tests or platforms where SharedPreferences is unavailable.
          }),
    );
  }

  Future<void> load() async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      prefs = null;
    }
    _systemBrightness = ui.PlatformDispatcher.instance.platformBrightness;

    var haveLocalChoice = false;
    if (prefs != null) {
      final stored = appThemeIdFromName(prefs.getString(_localIdKey));
      if (stored != null) {
        _themeId = stored;
        haveLocalChoice = true;
      }
      _autoEnabled = prefs.getBool(_autoKey) ?? false;
      _dayId = appThemeIdFromName(prefs.getString(_dayIdKey)) ?? _dayId;
      _nightId = appThemeIdFromName(prefs.getString(_nightIdKey)) ?? _nightId;
    }
    if (!haveLocalChoice) {
      await _carryOverLegacyRow();
    }
    if (_autoEnabled) _themeId = _autoTheme();
    notifyListeners();
    _syncNativeLaunchColor(_themeId);
  }

  /// One time only: an install that updates from the synced theme keeps the
  /// theme it was wearing, then never looks at that row again.
  Future<void> _carryOverLegacyRow() async {
    final store = archive;
    if (store == null) return;
    try {
      final rows = await store.database.allPreferences();
      for (final row in rows) {
        if (row['scope'] != kPreferenceScopeAccount) continue;
        if (row['key'] != preferenceKey) continue;
        if (row['deletedAtUtcMillis'] != null) continue;
        final id = appThemeIdFromName(row['value'] as String?);
        if (id != null) {
          _themeId = id;
          unawaited(_persist());
        }
        return;
      }
    } catch (_) {
      // Keep the default; the reader can choose again.
    }
  }

  /// Kept so a caller that still hands over a value from the old synced row
  /// compiles. It does nothing: the theme is no longer shared with the car.
  void applyStoredValue(String? value) {}

  /// The reader chose a theme.
  Future<void> select(AppThemeId id) async {
    if (id == _themeId) return;
    _themeId = id;
    notifyListeners();
    _syncNativeLaunchColor(id);
    await _persist();
  }

  Future<void> setAutoEnabled(bool value) async {
    if (_autoEnabled == value) return;
    _autoEnabled = value;
    if (value) {
      _themeId = _autoTheme();
      _syncNativeLaunchColor(_themeId);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> setDayThemeId(AppThemeId id) async {
    if (_dayId == id) return;
    _dayId = id;
    _applyAutoTheme();
    await _persist();
  }

  Future<void> setNightThemeId(AppThemeId id) async {
    if (_nightId == id) return;
    _nightId = id;
    _applyAutoTheme();
    await _persist();
  }

  /// Called when the system reports a light/dark change.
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
        _syncNativeLaunchColor(next);
        unawaited(_persist());
      }
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localIdKey, _themeId.name);
      await prefs.setBool(_autoKey, _autoEnabled);
      await prefs.setString(_dayIdKey, _dayId.name);
      await prefs.setString(_nightIdKey, _nightId.name);
    } catch (_) {
      // Best effort: the choice still holds for this session.
    }
  }
}
