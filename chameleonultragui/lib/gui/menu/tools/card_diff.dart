import 'package:chameleonultragui/generated/i18n/app_localizations.dart';
import 'package:chameleonultragui/main.dart';
import 'package:chameleonultragui/sharedprefsprovider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// 卡片对比：从卡库选两张已保存卡片，逐块 hex diff。
class CardDiffMenu extends StatefulWidget {
  const CardDiffMenu({super.key});

  @override
  State<CardDiffMenu> createState() => _CardDiffMenuState();
}

class _CardDiffMenuState extends State<CardDiffMenu> {
  CardSave? _left;
  CardSave? _right;

  AppLocalizations get l => AppLocalizations.of(context)!;

  List<CardSave> get _cards =>
      context.read<ChameleonGUIState>().sharedPreferencesProvider.getCards();

  Future<void> _pickCard(bool isLeft) async {
    final cards = _cards;
    if (cards.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('卡库为空，请先在读卡页保存卡片')),
        );
      }
      return;
    }
    CardSave? selected;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isLeft ? '选择左侧卡片' : '选择右侧卡片'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: cards.length,
            itemBuilder: (context, index) {
              final card = cards[index];
              final isCurrent = isLeft
                  ? card.id == (_left?.id)
                  : card.id == (_right?.id);
              return ListTile(
                leading: Icon(
                  card.data.isNotEmpty ? Icons.nfc : Icons.block,
                  color: isCurrent
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                title: Text(card.name.isEmpty ? card.uid : card.name),
                subtitle: Text(
                  'UID: ${card.uid} • ${card.data.length} 块数据',
                  style: const TextStyle(fontSize: 12),
                ),
                selected: isCurrent,
                onTap: () => selected = card,
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (selected != null) {
      setState(() {
        if (isLeft) {
          _left = selected;
        } else {
          _right = selected;
        }
      });
    }
  }

  int _blockCountOfSector(int sector) => sector < 32 ? 4 : 16;

  int _firstBlockOfSector(int sector) =>
      sector < 32 ? sector * 4 : 128 + (sector - 32) * 16;

  int _maxSector(int leftBlocks, int rightBlocks) {
    final maxBlocks = leftBlocks > rightBlocks ? leftBlocks : rightBlocks;
    if (maxBlocks <= 0) return 0;
    var sector = maxBlocks ~/ 4;
    if (maxBlocks % 4 != 0) sector++;
    return sector > 40 ? 40 : sector;
  }

  bool _listEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  ({int total, int same, int diff}) _computeDiff(CardSave a, CardSave b) {
    final total = a.data.length > b.data.length
        ? a.data.length
        : b.data.length;
    var same = 0;
    var diff = 0;
    for (var block = 0; block < total; block++) {
      final left = block < a.data.length ? a.data[block] : null;
      final right = block < b.data.length ? b.data[block] : null;
      if (left == null || right == null) {
        diff++;
        continue;
      }
      if (left.length != right.length || !_listEquals(left, right)) {
        diff++;
      } else {
        same++;
      }
    }
    return (total: total, same: same, diff: diff);
  }

  String _bytesToHexSpaced(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(' ')
          .toUpperCase();

  String _byteDiffDetail(List<int> left, List<int> right) {
    final details = <String>[];
    final length = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final l = i < left.length ? left[i] : null;
      final r = i < right.length ? right[i] : null;
      if (l != r) {
        details.add(
            '第 ${i + 1} 字节: ${l == null ? '缺失' : '$l'} → ${r == null ? '缺失' : '$r'}');
      }
    }
    return details.isEmpty ? '长度不同' : details.join('；');
  }

  @override
  Widget build(BuildContext context) {
    final left = _left;
    final right = _right;
    final summary =
        (left != null && right != null && left.data.isNotEmpty && right.data.isNotEmpty)
            ? _computeDiff(left, right)
            : null;

    Widget pickerCard(bool isLeft) {
      final card = isLeft ? left : right;
      return Expanded(
        child: Card(
          child: InkWell(
            onTap: () => _pickCard(isLeft),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isLeft ? Icons.arrow_back : Icons.arrow_forward,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isLeft ? '左侧卡片' : '右侧卡片',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    card == null
                        ? '点击选择卡片'
                        : '${card.name.isEmpty ? card.uid : card.name} (${card.data.length} 块)',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget metric(String label, String value,
        {bool good = false, bool bad = false}) {
      final colors = Theme.of(context).colorScheme;
      Color? valueColor;
      if (good) valueColor = colors.primary;
      if (bad) valueColor = colors.error;
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11)),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: valueColor,
              ),
            ),
          ],
        ),
      );
    }

    Widget blockWidget(int block, List<int>? leftBytes, List<int>? rightBytes) {
      final isDiff = leftBytes == null ||
          rightBytes == null ||
          !_listEquals(leftBytes, rightBytes);
      final colors = Theme.of(context).colorScheme;
      return SizedBox(
        width: 150,
        child: Card(
          color: isDiff ? colors.errorContainer : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: isDiff ? colors.error : colors.outlineVariant,
              width: isDiff ? 2 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '块 $block',
                      style:
                          Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: isDiff ? colors.onError : null,
                                fontWeight: FontWeight.bold,
                              ),
                    ),
                    if (isDiff) const Icon(Icons.difference, size: 14),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  leftBytes == null ? '(左缺失)' : _bytesToHexSpaced(leftBytes),
                  style: TextStyle(
                    fontFamily: 'RobotoMono',
                    fontSize: 11,
                    color: isDiff ? colors.onError : colors.onSurface,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  rightBytes == null
                      ? '(右缺失)'
                      : _bytesToHexSpaced(rightBytes),
                  style: TextStyle(
                    fontFamily: 'RobotoMono',
                    fontSize: 11,
                    color: isDiff ? colors.onError : colors.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (isDiff && leftBytes != null && rightBytes != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    '差异: ${_byteDiffDetail(leftBytes, rightBytes)}',
                    style: TextStyle(
                      fontFamily: 'RobotoMono',
                      fontSize: 10,
                      color: colors.onError,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('卡片对比'),
        actions: [
          IconButton(
            tooltip: '交换左右',
            onPressed: left != null && right != null
                ? () => setState(() {
                      final tmp = left;
                      _left = right;
                      _right = tmp;
                    })
                : null,
            icon: const Icon(Icons.swap_horiz),
          ),
          IconButton(
            tooltip: '清除选择',
            onPressed: left != null || right != null
                ? () => setState(() {
                      _left = null;
                      _right = null;
                    })
                : null,
            icon: const Icon(Icons.clear),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                pickerCard(true),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.compare_arrows),
                ),
                pickerCard(false),
              ],
            ),
          ),
          if (summary != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          metric('总块数', '${summary.total}'),
                          metric('相同', '${summary.same}', good: true),
                          metric('差异', '${summary.diff}',
                              bad: summary.diff > 0),
                          metric(
                              '相同率',
                              summary.total == 0
                                  ? '—'
                                  : '${(summary.same * 100 / summary.total).toStringAsFixed(1)}%'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        left!.data.length != right!.data.length
                            ? '注意：两张卡片块数不同（左 ${left.data.length} 块 / 右 ${right.data.length} 块），'
                                '缺失块计为差异并高亮显示。'
                            : '所有块均按字节比较，差异块标红显示。',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (left == null || right == null || summary == null)
            const Expanded(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('请分别点击左右卡片选择已保存的卡片'),
                ),
              ),
            )
          else
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  for (var sector = 0;
                      sector <
                          _maxSector(left!.data.length, right!.data.length);
                      sector++)
                    _sectorCard(left!, right!, sector, blockWidget),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectorCard(
      CardSave left, CardSave right, int sector, Widget Function(
              int, List<int>?, List<int>?) blockWidget) {
    final blockCount = _blockCountOfSector(sector);
    final first = _firstBlockOfSector(sector);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '扇区 $sector',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var offset = 0; offset < blockCount; offset++)
                  blockWidget(
                    first + offset,
                    first + offset < left.data.length
                        ? left.data[first + offset].toList()
                        : null,
                    first + offset < right.data.length
                        ? right.data[first + offset].toList()
                        : null,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}