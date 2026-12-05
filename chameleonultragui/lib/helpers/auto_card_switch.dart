import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Auto card switch (auto-switch) state.
///
/// Ported from the commercial 2.6.0 build (evidence strings
/// `DeviceAutoSwitchPause`, `pauseDeviceAutoSwitch`, `resumeDeviceAutoSwitch`):
/// when the device detects a new card, the app switches to the slot that
/// matches that card automatically. Manual operations can temporarily pause
/// the behaviour so the active slot stays locked.
///
/// This helper intentionally has **no** bridge import: it only makes the
/// decision (`maybeAutoSwitch` returns `true` meaning "switch now"), while
/// the caller executes the actual slot switch via
/// `Chameleon.activateSlot`.
class AutoCardSwitch extends ChangeNotifier {
  AutoCardSwitch._privateConstructor();

  static final AutoCardSwitch _instance = AutoCardSwitch._privateConstructor();

  factory AutoCardSwitch() {
    return _instance;
  }

  static AutoCardSwitch get instance => _instance;

  /// SharedPreferences key for the master switch (defaults to `true`).
  static const String enabledKey = 'device_auto_switch_enabled_v1';

  SharedPreferences? _prefs;
  bool _enabled = true;
  bool _paused = false;
  int _pauseCount = 0;

  /// Whether auto switching is currently allowed.
  bool get isEnabled => _enabled;

  /// Loads the persisted master switch. Safe to call more than once.
  Future<void> loadEnabled() async {
    _prefs = await SharedPreferences.getInstance();
    final value = _prefs?.getBool(enabledKey);
    _enabled = value ?? true;
    notifyListeners();
  }

  /// Persists the master switch.
  Future<void> saveEnabled(bool value) async {
    if (_enabled == value) {
      return;
    }
    _enabled = value;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setBool(enabledKey, value);
    notifyListeners();
  }

  /// Pauses auto switching. Nested: pausing twice requires resuming twice.
  ///
  /// Returns the pause state *before* this call (`false` means the feature
  /// was active before pausing).
  bool pauseDeviceAutoSwitch() {
    final wasPaused = _paused;
    _pauseCount++;
    _paused = true;
    if (!wasPaused) {
      notifyListeners();
    }
    return wasPaused;
  }

  /// Resumes auto switching (nesting-aware counterpart of
  /// [pauseDeviceAutoSwitch]).
  ///
  /// Returns the pause state *before* this call (`true` means it was paused
  /// before resuming).
  bool resumeDeviceAutoSwitch() {
    final wasPaused = _paused;
    if (_pauseCount > 0) {
      _pauseCount--;
    }
    _paused = _pauseCount > 0;
    if (wasPaused && !_paused) {
      notifyListeners();
    }
    return wasPaused;
  }

  /// Whether auto switching is currently paused.
  bool isPaused() => _paused;

  /// Decision point for the reading card page.
  ///
  /// Returns `true` when a slot switch should happen right now: the master
  /// switch is on, auto switching is not paused, and a non-empty [uid] was
  /// detected. The actual switch is performed by the caller (e.g.
  /// `Chameleon.activateSlot`) so this file stays free of bridge imports.
  bool maybeAutoSwitch(String uid) {
    if (uid.isEmpty) {
      return false;
    }
    if (!_enabled) {
      return false;
    }
    if (_paused) {
      return false;
    }
    return true;
  }
}