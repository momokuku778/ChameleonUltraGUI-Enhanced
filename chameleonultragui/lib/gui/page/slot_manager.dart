import 'package:chameleonultragui/gui/menu/dialogs/slot/slot_dialogs.dart';
import 'package:chameleonultragui/helpers/slot_library.dart';
import 'package:flutter/material.dart';

/// App-level slot manager page: a library of up to 100 logical slots
/// (ported from the commercial slot_manager + slot_manager_* helpers).
///
/// Renders a 3-per-row grid of frosted rounded cards. Tapping a card opens
/// the edit dialog (name / enabled / card UID import / fence / delete).
/// Multi-select mode offers batch move (up/down), bulk delete and bulk
/// enable/disable. The library is persisted via [SlotLibrary].
class SlotManagerPage extends StatefulWidget {
  const SlotManagerPage({super.key});

  @override
  State<SlotManagerPage> createState() => _SlotManagerPageState();
}

class _SlotManagerPageState extends State<SlotManagerPage> {
  final SlotLibrary _library = SlotLibrary.instance;

  bool _selectMode = false;
  final Set<int> _selected = {};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _library.load().then((_) {
      if (mounted) {
        setState(() => _loaded = true);
      }
    });
  }

  List<AppSlot> get _slots => _library.getSlots();

  void _reload() {
    if (mounted) {
      setState(() {});
    }
  }

  void _toggleSelectMode() {
    setState(() {
      _selectMode = !_selectMode;
      _selected.clear();
    });
  }

  void _toggleSelected(int index) {
    setState(() {
      if (_selected.contains(index)) {
        _selected.remove(index);
      } else {
        _selected.add(index);
      }
    });
  }

  Future<void> _moveSelected(int delta) async {
    final indices = _selected.toList()..sort();
    if (indices.isEmpty) {
      return;
    }
    for (final index in indices) {
      await _library.moveSlot(index, index + delta);
    }
    setState(() {
      _selected
        ..clear()
        ..addAll(indices.map((i) => i + delta).where((i) => i >= 0 && i < _library.length));
    });
  }

  Future<void> _deleteSelected() async {
    final count = _selected.length;
    if (count == 0) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除选中槽位'),
        content: Text('确定删除选中的 $count 个槽位吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _library.deleteSlots(_selected.toList());
    setState(() {
      _selected.clear();
    });
  }

  Future<void> _setAllEnabled(bool enabled) async {
    await _library.setAllEnabled(enabled);
  }

  void _openEdit(AppSlot slot) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AppSlotEditDialog(
        slot: slot,
        library: _library,
        onChanged: _reload,
      ),
    );
  }

  void _openExport(AppSlot slot) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AppSlotExportDialog(slot: _library.exportCard(slot.index)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slots = _slots;
    final summary = _library.getUsedSlotsSummary();
    return Scaffold(
      appBar: AppBar(
        title: const Text('卡槽管理'),
        actions: [
          IconButton(
            tooltip: '多选',
            onPressed: _toggleSelectMode,
            icon: Icon(_selectMode ? Icons.check_circle : Icons.check_circle_outline),
          ),
          IconButton(
            tooltip: '扩展槽位',
            onPressed: slots.length >= SlotLibrary.maxSlots
                ? null
                : () => _library
                    .expandTo(SlotLibrary.maxSlots)
                    .then((_) => _reload()),
            icon: const Icon(Icons.expand_more),
          ),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildSummaryBar(slots.length, summary),
                if (_selectMode) _buildSelectToolbar(slots.length),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.82,
                    ),
                    itemCount: slots.length,
                    itemBuilder: (context, position) {
                      final slot = slots[position];
                      return _SlotCard(
                        slot: slot,
                        selectMode: _selectMode,
                        selected: _selected.contains(slot.index),
                        onTap: () {
                          if (_selectMode) {
                            _toggleSelected(slot.index);
                          } else {
                            _openEdit(slot);
                          }
                        },
                        onEnabledChanged: (value) {
                          if (value) {
                            _library.enableSlot(slot.index);
                          } else {
                            _library.disableSlot(slot.index);
                          }
                          _reload();
                        },
                        onExport: () => _openExport(slot),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSummaryBar(int total, SlotUsageSummary summary) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xCCF7F8FA),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '槽位总数：$total / ${SlotLibrary.maxSlots}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '已启用 ${summary.enabledCount} · 已导入卡片 ${summary.importedCount}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: total < SlotLibrary.maxSlots
                ? () async {
                    await _library.expandTo(SlotLibrary.maxSlots);
                    _reload();
                  }
                : null,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('扩展到 100'),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectToolbar(int total) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xCCF7F8FA),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '已选 ${_selected.length} 个槽位',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton.icon(
            onPressed: _selected.isEmpty ? null : () => _moveSelected(-1),
            icon: const Icon(Icons.arrow_upward, size: 18),
            label: const Text('上移'),
          ),
          TextButton.icon(
            onPressed: _selected.isEmpty ? null : () => _moveSelected(1),
            icon: const Icon(Icons.arrow_downward, size: 18),
            label: const Text('下移'),
          ),
          TextButton.icon(
            onPressed: _selected.isEmpty ? null : _deleteSelected,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('删除'),
          ),
          TextButton.icon(
            onPressed: () => _setAllEnabled(true),
            icon: const Icon(Icons.power_settings_new, size: 18),
            label: const Text('全启'),
          ),
          TextButton.icon(
            onPressed: () => _setAllEnabled(false),
            icon: const Icon(Icons.power_off, size: 18),
            label: const Text('全停'),
          ),
        ],
      ),
    );
  }
}

/// A single frosted rounded slot card in the grid.
class _SlotCard extends StatelessWidget {
  final AppSlot slot;
  final bool selectMode;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<bool> onEnabledChanged;
  final VoidCallback onExport;

  const _SlotCard({
    required this.slot,
    required this.selectMode,
    required this.selected,
    required this.onTap,
    required this.onEnabledChanged,
    required this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final color = Colors.green;
    final uid = slot.cardUid;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: selected
                ? color.withOpacity(0.10)
                : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? color : Colors.black.withOpacity(0.05),
              width: selected ? 1.6 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      slot.name.isEmpty ? '槽位 ${slot.index + 1}' : slot.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (selectMode)
                    Icon(
                      selected ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 18,
                      color: selected ? color : Colors.grey,
                    )
                  else
                    Switch(
                      value: slot.enabled,
                      onChanged: onEnabledChanged,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Center(
                  child: Text(
                    uid == null || uid.isEmpty ? '未导入卡片' : slot.uidSummary,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: (uid == null || uid.isEmpty)
                          ? Colors.grey
                          : Colors.black87,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (slot.fenceName != null && slot.fenceName!.isNotEmpty)
                    Row(
                      children: [
                        Icon(Icons.location_on, size: 12, color: Colors.amber[700]),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            slot.fenceName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    const SizedBox.shrink(),
                  if (!selectMode)
                    GestureDetector(
                      onTap: onExport,
                      child: const Icon(
                        Icons.ios_share,
                        size: 16,
                        color: Colors.blueGrey,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}