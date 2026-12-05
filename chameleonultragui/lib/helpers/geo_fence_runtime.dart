import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A geo fence: a circular area around a home (or any location).
///
/// Persisted as JSON inside the [kFenceDataKey] SharedPreferences entry:
/// [{"name","lat","lng","radiusM","enabled"}, ...]
class GeoFence {
  String name;
  double lat;
  double lng;
  double radiusM;
  bool enabled;

  GeoFence({
    required this.name,
    required this.lat,
    required this.lng,
    this.radiusM = 200,
    this.enabled = true,
  });

  factory GeoFence.fromJson(Map<String, dynamic> data) {
    return GeoFence(
      name: (data['name'] as String?) ?? '',
      lat: (data['lat'] as num?)?.toDouble() ?? 0,
      lng: (data['lng'] as num?)?.toDouble() ?? 0,
      radiusM: (data['radiusM'] as num?)?.toDouble() ?? 200,
      enabled: (data['enabled'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'lat': lat,
        'lng': lng,
        'radiusM': radiusM,
        'enabled': enabled,
      };

  String toJsonString() => jsonEncode(toJson());

  factory GeoFence.fromJsonString(String source) =>
      GeoFence.fromJson(jsonDecode(source) as Map<String, dynamic>);
}

/// Runtime for the GeoFence feature.
///
/// Mirrors the commercial 2.6.0 behaviour:
/// - fences live under SharedPreferences key `geo_fences` (JSON list)
/// - restore seconds live under `geo_fence_slot_restore_sec_v1`
/// - restore slot names live under `geo_fence_slot_names` (List<String>)
/// - the hit cache toggle lives under `geo_fence_cache_enable`
/// - the one-time guide banner is gated by `geo_fence_bg_guide_done_v1`
class GeoFenceRuntime with ChangeNotifier {
  GeoFenceRuntime._privateConstructor();

  static final GeoFenceRuntime _instance =
      GeoFenceRuntime._privateConstructor();

  factory GeoFenceRuntime() => _instance;

  static const String kFenceDataKey = 'geo_fences';
  static const String kRestoreSecKey = 'geo_fence_slot_restore_sec_v1';
  static const String kSlotNamesKey = 'geo_fence_slot_names';
  static const String kCacheEnableKey = 'geo_fence_cache_enable';
  static const String kBgGuideDoneKey = 'geo_fence_bg_guide_done_v1';

  static const int kDefaultRestoreSec = 30;
  static const double kEarthRadiusM = 6371000;

  List<GeoFence> _fences = [];
  int _restoreSec = kDefaultRestoreSec;
  List<String> _slotNames = [];
  bool _cacheEnable = true;
  bool _bgGuideDone = false;

  List<GeoFence> get fences => List.unmodifiable(_fences);
  int get restoreSec => _restoreSec;
  List<String> get slotNames => List.unmodifiable(_slotNames);
  bool get cacheEnable => _cacheEnable;
  bool get bgGuideDone => _bgGuideDone;

  /// Load every geo-fence related value from SharedPreferences.
  Future<void> loadAll() async {
    final prefs = await SharedPreferences.getInstance();

    final raw = prefs.getString(kFenceDataKey);
    List<GeoFence> decoded = [];
    if (raw != null && raw.isNotEmpty) {
      for (final item in jsonDecode(raw) as List<dynamic>) {
        try {
          decoded.add(GeoFence.fromJson(item as Map<String, dynamic>));
        } catch (_) {
          // Skip malformed entries rather than failing the whole load.
        }
      }
    }
    _fences = decoded;

    _restoreSec = prefs.getInt(kRestoreSecKey) ?? kDefaultRestoreSec;
    _slotNames = prefs.getStringList(kSlotNamesKey) ?? [];
    _cacheEnable = prefs.getBool(kCacheEnableKey) ?? true;
    _bgGuideDone = prefs.getBool(kBgGuideDoneKey) ?? false;

    notifyListeners();
  }

  /// Load just the fence list (cheap reload after edits).
  Future<List<GeoFence>> loadGeoFenceData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(kFenceDataKey);
    List<GeoFence> decoded = [];
    if (raw != null && raw.isNotEmpty) {
      for (final item in jsonDecode(raw) as List<dynamic>) {
        try {
          decoded.add(GeoFence.fromJson(item as Map<String, dynamic>));
        } catch (_) {
          // skip malformed entries
        }
      }
    }
    _fences = decoded;
    notifyListeners();
    return List.unmodifiable(_fences);
  }

  /// Persist the full fence list.
  Future<void> saveGeoFenceData(List<GeoFence> fences) async {
    final prefs = await SharedPreferences.getInstance();
    final json = jsonEncode(fences.map((f) => f.toJson()).toList());
    await prefs.setString(kFenceDataKey, json);
    _fences = List.of(fences);
    notifyListeners();
  }

  Future<bool> loadGeoFenceEnable() async {
    final prefs = await SharedPreferences.getInstance();
    _cacheEnable = prefs.getBool(kCacheEnableKey) ?? true;
    notifyListeners();
    return _cacheEnable;
  }

  Future<void> saveGeoFenceEnable(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kCacheEnableKey, enabled);
    _cacheEnable = enabled;
    notifyListeners();
  }

  Future<List<String>> loadSlotNames() async {
    final prefs = await SharedPreferences.getInstance();
    _slotNames = prefs.getStringList(kSlotNamesKey) ?? [];
    notifyListeners();
    return List.unmodifiable(_slotNames);
  }

  Future<void> saveSlotNames(List<String> names) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(kSlotNamesKey, names);
    _slotNames = List.of(names);
    notifyListeners();
  }

  Future<int> loadRestoreSec() async {
    final prefs = await SharedPreferences.getInstance();
    _restoreSec = prefs.getInt(kRestoreSecKey) ?? kDefaultRestoreSec;
    notifyListeners();
    return _restoreSec;
  }

  Future<void> saveRestoreSec(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    final clamped = seconds < 0 ? 0 : seconds;
    await prefs.setInt(kRestoreSecKey, clamped);
    _restoreSec = clamped;
    notifyListeners();
  }

  Future<bool> isBgGuideDone() async {
    final prefs = await SharedPreferences.getInstance();
    _bgGuideDone = prefs.getBool(kBgGuideDoneKey) ?? false;
    notifyListeners();
    return _bgGuideDone;
  }

  Future<void> markBgGuideDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kBgGuideDoneKey, true);
    _bgGuideDone = true;
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Hit detection
  // ------------------------------------------------------------------

  /// Haversine great-circle distance in meters between two coordinates.
  static double haversineMeters(
      double lat1, double lng1, double lat2, double lng2) {
    final double dLat = _toRadians(lat2 - lat1);
    final double dLng = _toRadians(lng2 - lng1);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) * math.cos(_toRadians(lat2)) *
            math.sin(dLng / 2) * math.sin(dLng / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return kEarthRadiusM * c;
  }

  /// Check every enabled fence against the current location.
  ///
  /// [onHit] is invoked when the device is inside a fence. When hit caching
  /// is enabled (`geo_fence_cache_enable`), fences that already fired during
  /// this session are skipped, so the restore flow does not repeat; when the
  /// toggle is off the callback fires on every check.
  ///
  /// [currentLat]/[currentLng] are optional because the plain SDK has no GPS
  /// provider: the caller may pass a known position, or omit it to skip the
  /// position-based check entirely.
  Future<void> checkNow({
    double? currentLat,
    double? currentLng,
    void Function(String fenceName)? onHit,
  }) async {
    if (currentLat == null || currentLng == null) {
      return;
    }

    for (final fence in fences) {
      if (!fence.enabled) {
        _lastHitName.remove(fence.name);
        continue;
      }

      if (_cacheEnable && _lastHitName.contains(fence.name)) {
        // Already triggered this session; do not re-fire.
        continue;
      }

      final double distance =
          haversineMeters(currentLat, currentLng, fence.lat, fence.lng);

      if (distance <= fence.radiusM) {
        if (_cacheEnable) {
          _lastHitName.add(fence.name);
        }
        onHit?.call(fence.name);
      }
    }
  }

  /// Clear a single cached hit so the fence can fire again.
  void clearHitCache(String fenceName) {
    _lastHitName.remove(fenceName);
  }

  /// Clear all cached hits.
  void clearHitCacheAll() {
    _lastHitName.clear();
  }

  /// Per-session cache of fence names that already triggered a restore.
  final Set<String> _lastHitName = {};
}

double _toRadians(double degree) => degree * math.pi / 180;