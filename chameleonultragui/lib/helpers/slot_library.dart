import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A logical slot in the app-level slot library.
///
/// This is an app-side concept (not tied to the device's 8 physical slots):
/// the library can hold up to [SlotLibrary.maxSlots] logical slots and is
/// persisted in SharedPreferences as a JSON list.
class AppSlot {
  int index;
  String name;
  bool enabled;
  String? cardUid;
  String? fenceName;
  String? cardName;

  AppSlot({
    required this.index,
    required this.name,
    this.enabled = true,
    this.cardUid,
    this.fenceName,
    this.cardName,
  });

  factory AppSlot.fromJson(Map<String, dynamic> json) {
    return AppSlot(
      index: (json['index'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      enabled: json['enabled'] as bool? ?? true,
      cardUid: json['cardUid'] as String?,
      fenceName: json['fenceName'] as String?,
      cardName: json['cardName'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'index': index,
      'name': name,
      'enabled': enabled,
      if (cardUid != null) 'cardUid': cardUid,
      if (fenceName != null) 'fenceName': fenceName,
      if (cardName != null) 'cardName': cardName,
    };
  }

  /// Short summary used by the grid cards, e.g. "D4F2…8A01".
  String get uidSummary {
    final uid = cardUid;
    if (uid == null || uid.isEmpty) {
      return '未导入卡片';
    }
    if (uid.length <= 8) {
      return uid;
    }
    return '${uid.substring(0, 4)}…${uid.substring(uid.length - 4)}';
  }
}

/// Summary of slot usage.
class SlotUsageSummary {
  final int enabledCount;
  final int importedCount;

  const SlotUsageSummary(this.enabledCount, this.importedCount);

  @override
  String toString() =>
      'SlotUsageSummary(enabled: $enabledCount, imported: $importedCount)';
}

/// App-level slot library with up to 100 logical slots.
///
/// Persisted under the SharedPreferences key
/// `app_slot_library_v1` as a JSON list of [AppSlot] objects. On first run
/// 20 slots are generated (index 0..19, named "槽位 i+1") and the library can
/// be expanded up to [maxSlots] via [expandTo].
class SlotLibrary {
  SlotLibrary._internal();

  static final SlotLibrary instance = SlotLibrary._internal();

  factory SlotLibrary() => instance;

  static const String storageKey = 'app_slot_library_v1';
  static const int maxSlots = 100;
  static const int defaultSlotCount = 20;

  List<AppSlot> _slots = [];
  bool _loaded = false;

  SharedPreferences? _prefs;

  bool get isLoaded => _loaded;

  List<AppSlot> getSlots() => List.unmodifiable(_slots);

  int get length => _slots.length;

  AppSlot? getSlot(int index) {
    if (index < 0 || index >= _slots.length) {
      return null;
    }
    return _slots[index];
  }

  /// Loads the library from SharedPreferences (or generates defaults).
  Future<void> load() async {
    _prefs ??= await SharedPreferences.getInstance();
    final raw = _prefs!.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      _slots = _generateSlots(defaultSlotCount);
      await _persist();
    } else {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        final slots = <AppSlot>[];
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            slots.add(AppSlot.fromJson(item));
          }
        }
        _slots = slots;
      } catch (_) {
        _slots = _generateSlots(defaultSlotCount);
        await _persist();
      }
    }
    _loaded = true;
  }

  List<AppSlot> _generateSlots(int count) {
    return List.generate(count, (i) {
      return AppSlot(index: i, name: '槽位 ${i + 1}');
    });
  }

  Future<void> _persist() async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(
      storageKey,
      jsonEncode(_slots.map((s) => s.toJson()).toList()),
    );
  }

  /// Renames a slot.
  Future<void> setSlotName(int index, String name) async {
    final slot = _slots[index];
    if (slot == null) {
      return;
    }
    slot.name = name;
    await _persist();
  }

  /// Enables a slot.
  Future<void> enableSlot(int index) async {
    final slot = _slots[index];
    if (slot == null || slot.enabled) {
      return;
    }
    slot.enabled = true;
    await _persist();
  }

  /// Disables a slot.
  Future<void> disableSlot(int index) async {
    final slot = _slots[index];
    if (slot == null || !slot.enabled) {
      return;
    }
    slot.enabled = false;
    await _persist();
  }

  /// Enables/disables every slot.
  Future<void> setAllEnabled(bool enabled) async {
    for (final slot in _slots) {
      slot.enabled = enabled;
    }
    await _persist();
  }

  /// Deletes several slots; indices are reindexed afterwards.
  Future<void> deleteSlots(List<int> indices) async {
    final sorted = indices.where((i) => i >= 0 && i < _slots.length).toSet();
    if (sorted.isEmpty) {
      return;
    }
    final removed = _slots.where((s) => sorted.contains(s.index)).toList();
    _slots = _slots.where((s) => !sorted.contains(s.index)).toList();
    for (var i = 0; i < _slots.length; i++) {
      _slots[i].index = i;
    }
    await _persist();
    removed.forEach((s) => s.index = -1);
  }

  /// Moves a slot from position [from] to position [to].
  Future<void> moveSlot(int from, int to) async {
    if (from < 0 || from >= _slots.length) {
      return;
    }
    final target = to.clamp(0, _slots.length - 1);
    final item = _slots.removeAt(from);
    _slots.insert(target, item);
    for (var i = 0; i < _slots.length; i++) {
      _slots[i].index = i;
    }
    await _persist();
  }

  /// Expands the library to [n] slots (never beyond [maxSlots]).
  Future<void> expandTo(int n) async {
    final target = n.clamp(0, maxSlots);
    while (_slots.length < target) {
      final i = _slots.length;
      _slots.add(AppSlot(index: i, name: '槽位 ${i + 1}'));
    }
    await _persist();
  }

  /// Usage summary: enabled count + imported-card count.
  SlotUsageSummary getUsedSlotsSummary() {
    var enabled = 0;
    var imported = 0;
    for (final slot in _slots) {
      if (slot.enabled) {
        enabled++;
      }
      if (slot.cardUid != null && slot.cardUid!.isNotEmpty) {
        imported++;
      }
    }
    return SlotUsageSummary(enabled, imported);
  }

  /// Records an imported card in the given slot.
  Future<void> importCard(int slot, String uid, String name) async {
    final s = _slots[slot];
    if (s == null) {
      return;
    }
    s.cardUid = uid;
    if (name.isNotEmpty) {
      s.cardName = name;
    }
    await _persist();
  }

  /// Returns the card record of the given slot (null when no card).
  AppSlot? exportCard(int slot) {
    if (slot < 0 || slot >= _slots.length) {
      return null;
    }
    final s = _slots[slot];
    if (s.cardUid == null || s.cardUid!.isEmpty) {
      return null;
    }
    return AppSlot(
      index: s.index,
      name: s.name,
      enabled: s.enabled,
      cardUid: s.cardUid,
      fenceName: s.fenceName,
      cardName: s.cardName,
    );
  }

  /// Attaches (or clears) a fence association to a slot.
  Future<void> setFenceName(int index, String? fenceName) async {
    final slot = _slots[index];
    if (slot == null) {
      return;
    }
    slot.fenceName = (fenceName == null || fenceName.isEmpty) ? null : fenceName;
    await _persist();
  }
}