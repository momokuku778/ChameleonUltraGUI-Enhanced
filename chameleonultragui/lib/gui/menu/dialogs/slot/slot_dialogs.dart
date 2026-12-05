import 'package:chameleonultragui/helpers/slot_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Edit dialog for a single app-level slot:
/// name, enabled toggle, card UID import input, and delete.
///
/// Notifies the caller through [onChanged] after any mutation.
class AppSlotEditDialog extends StatefulWidget {
  final AppSlot slot;
  final SlotLibrary library;
  final VoidCallback onChanged;

  const AppSlotEditDialog({
    super.key,
    required this.slot,
    required this.library,
    required this.onChanged,
  });

  @override
  State<AppSlotEditDialog> createState() => _AppSlotEditDialogState();
}

class _AppSlotEditDialogState extends State<AppSlotEditDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _uidController;
  late final TextEditingController _fenceController;
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    final slot = widget.slot;
    _nameController = TextEditingController(text: slot.name);
    _uidController = TextEditingController(text: slot.cardUid ?? '');
    _fenceController = TextEditingController(text: slot.fenceName ?? '');
    _enabled = slot.enabled;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _uidController.dispose();
    _fenceController.dispose();
    super.dispose();
  }

  void _notifyChanged() {
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑槽位'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: '槽位名称',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('启用'),
              value: _enabled,
              onChanged: (v) {
                setState(() => _enabled = v);
                if (v) {
                  widget.library.enableSlot(widget.slot.index);
                } else {
                  widget.library.disableSlot(widget.slot.index);
                }
                _notifyChanged();
              },
            ),
            TextField(
              controller: _uidController,
              decoration: const InputDecoration(
                labelText: '卡片 UID',
                hintText: '导入卡片 UID，如 04A3B2C1D4E5F6',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fenceController,
              decoration: const InputDecoration(
                labelText: '关联围栏（可选）',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () async {
            final index = widget.slot.index;
            await widget.library.setSlotName(index, _nameController.text.trim());
            await widget.library.setFenceName(index, _fenceController.text.trim());
            final uid = _uidController.text.trim();
            if (uid.isNotEmpty) {
              await widget.library.importCard(index, uid, _uidController.text.trim());
            }
            _notifyChanged();
            if (context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// Export dialog: shows the slot's card data as text with a copy button.
class AppSlotExportDialog extends StatelessWidget {
  final AppSlot? slot;
  final VoidCallback? onCopied;

  const AppSlotExportDialog({
    super.key,
    required this.slot,
    this.onCopied,
  });

  String _buildText(AppSlot s) {
    final buffer = StringBuffer()
      ..writeln('槽位：${s.index + 1}（${s.name}）')
      ..writeln('启用：${s.enabled ? '是' : '否'}');
    if (s.cardUid != null && s.cardUid!.isNotEmpty) {
      buffer
        ..writeln('卡片 UID：${s.cardUid}')
        ..writeln('卡片名称：${s.cardName ?? '（未命名）'}');
    } else {
      buffer.writeln('卡片 UID：未导入');
    }
    buffer.writeln('关联围栏：${s.fenceName ?? '无'}');
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final s = slot;
    final hasCard = s != null && (s.cardUid ?? '').isNotEmpty;
    return AlertDialog(
      title: const Text('导出槽位卡片'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!hasCard)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('该槽位未导入卡片。'),
              )
            else ...[
              SelectableText(
                _buildText(s!),
                style: const TextStyle(height: 1.4),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        FilledButton.icon(
          onPressed: hasCard
              ? () async {
                  await Clipboard.setData(
                    ClipboardData(text: _buildText(s!)),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已复制到剪贴板')),
                    );
                    onCopied?.call();
                    Navigator.of(context).pop();
                  }
                }
              : null,
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('复制'),
        ),
      ],
    );
  }
}