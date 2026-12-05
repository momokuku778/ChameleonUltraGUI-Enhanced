import 'dart:async';

import 'package:chameleonultragui/bridge/chameleon.dart';
import 'package:chameleonultragui/connector/serial_abstract.dart';
import 'package:chameleonultragui/generated/i18n/app_localizations.dart';
import 'package:chameleonultragui/gui/component/card_button.dart';
import 'package:chameleonultragui/gui/menu/dialogs/dictionary/edit.dart';
import 'package:chameleonultragui/gui/page/read_card.dart';
import 'package:chameleonultragui/helpers/definitions.dart';
import 'package:chameleonultragui/helpers/general.dart';
import 'package:chameleonultragui/helpers/mifare_classic/general.dart';
import 'package:chameleonultragui/main.dart';
import 'package:chameleonultragui/sharedprefsprovider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// 字典攻击：逐扇区用字典批量校验 Mifare Classic 密钥。
class DictionaryAttackMenu extends StatefulWidget {
  const DictionaryAttackMenu({super.key});

  @override
  State<DictionaryAttackMenu> createState() => _DictionaryAttackMenuState();
}

class _DictionaryAttackMenuState extends State<DictionaryAttackMenu> {
  final _uidController = TextEditingController();
  final List<CardSave> _savedCards = [];
  Dictionary? _dictionary;
  bool _busy = false;
  bool _scanning = false;
  String? _error;
  String _progressText = '';
  double _progressValue = 0;
  int _currentSector = -1;
  int _testedKeys = 0;
  Timer? _timer;
  DateTime _attackStarted = DateTime.now();

  /// sector -> (keyType -> key)
  final Map<int, Map<int, Uint8List>> _found = {};

  AppLocalizations get l => AppLocalizations.of(context)!;

  @override
  void initState() {
    super.initState();
    _refreshSavedCards();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _uidController.dispose();
    super.dispose();
  }

  void _refreshSavedCards() {
    _savedCards
      ..clear()
      ..addAll(
        context.read<ChameleonGUIState>().sharedPreferencesProvider.getCards(),
      );
  }

  void _startStatsTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && _busy) setState(() {});
    });
  }

  void _stopStatsTimer() {
    _timer?.cancel();
    _timer = null;
  }

  int _remainingSectors() {
    final sectorCount = mfClassicGetSectorCount(_cardType());
    if (sectorCount == 0) return 0;
    var remaining = 0;
    for (var sector = 0; sector < sectorCount; sector++) {
      if (!_sectorComplete(sector)) remaining++;
    }
    return remaining;
  }

  MifareClassicType _cardType() {
    // 优先用卡库中匹配卡的类型，其次默认 1K
    final uid = _uidController.text.trim().replaceAll(' ', '').toUpperCase();
    for (final card in _savedCards) {
      if (card.uid.toUpperCase() == uid) {
        if (card.tag == TagType.mifare4K) return MifareClassicType.m4k;
        if (card.tag == TagType.mifare2K) return MifareClassicType.m2k;
        if (card.tag == TagType.mifareMini) return MifareClassicType.mini;
        return MifareClassicType.m1k;
      }
    }
    return MifareClassicType.m1k;
  }

  bool _sectorComplete(int sector) {
    final entry = _found[sector];
    return entry != null && entry.length >= 2;
  }

  String _speedText() {
    final seconds =
        DateTime.now().difference(_attackStarted).inMilliseconds / 1000.0;
    if (seconds <= 0) return '0';
    return (_testedKeys / seconds).toStringAsFixed(1);
  }

  String _etaText() {
    if (_testedKeys <= 0) return '—';
    final seconds =
        _attackStarted.difference(DateTime.now()).inMilliseconds / 1000.0;
    if (seconds <= 0) return '—';
    final keysPerSecond = _testedKeys / seconds;
    if (keysPerSecond <= 0) return '—';
    final dictionary = _dictionary;
    if (dictionary == null) return '—';
    final remainingKeys = _remainingSectors() * dictionary.keys.length;
    if (remainingKeys <= 0) return '0 秒';
    return '${(remainingKeys / keysPerSecond).round()} 秒';
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    if (text.contains('timeout') || text.contains('Timeout')) {
      return '操作超时：请重试或检查设备连接';
    }
    if (text.contains('Sector key check failed')) {
      return '密钥校验失败：设备返回错误状态';
    }
    if (text.contains('Invalid sector key check response length')) {
      return '设备返回数据格式异常：固件可能不支持批量校验';
    }
    if (text.contains('未检测到卡片')) {
      return '读卡失败：请确认卡片在天线范围内';
    }
    return text;
  }

  Future<void> _update(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _progressText = '';
      _progressValue = 0;
      _currentSector = -1;
      _testedKeys = 0;
      _attackStarted = DateTime.now();
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      _stopStatsTimer();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() => _update(() async {
    setState(() => _scanning = true);
    try {
      final (info, mfc, _) = await readHFInfo(context, () {});
      if (!mounted) return;
      if (!info.cardExist) throw StateError('未检测到卡片');
      if (mfc.type == MifareClassicType.none) {
        throw StateError('当前卡片不是 Mifare Classic');
      }
      _uidController.text = info.uid;
      _refreshSavedCards();
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  });

  void _reset() {
    _found.clear();
    _error = null;
    _progressText = '';
    _progressValue = 0;
    _currentSector = -1;
    _testedKeys = 0;
  }

  Future<void> _attack() => _update(() async {
    final dictionary = _dictionary;
    if (dictionary == null) {
      setState(() => _error = '请先选择字典');
      return;
    }
    final keys = dictionary.keys.where((key) => key.length == 6).toList();
    if (keys.isEmpty) {
      setState(() => _error = '字典中没有 6 字节（Mifare Classic）密钥');
      return;
    }
    final uid = _uidController.text.trim().replaceAll(' ', '').toUpperCase();
    if (uid.isEmpty) {
      setState(() => _error = '请先读卡或输入卡片 UID');
      return;
    }
    _reset();
    _startStatsTimer();

    final appState = context.read<ChameleonGUIState>();
    final communicator = appState.communicator!;
    final sectorCount = mfClassicGetSectorCount(_cardType());
    if (sectorCount == 0) {
      throw StateError('无法识别卡片扇区数，请检查扫描结果');
    }
    final chunkSize =
        appState.connector!.connectionType == ConnectionType.ble ? 32 : 64;

    try {
      if (!await communicator.isReaderDeviceMode()) {
        await communicator.setReaderDeviceMode(true);
      }
      if (!await communicator.detectMf1Support()) {
        throw StateError('设备未检测到 Mifare Classic 卡片');
      }

      for (var sector = 0; sector < sectorCount; sector++) {
        if (_sectorComplete(sector)) continue;
        _currentSector = sector;
        final mask = _buildMask(sector);
        for (final chunk in _partition(keys, chunkSize)) {
          Map<int, Uint8List> found;
          try {
            found = await communicator.mf1CheckKeysOfSectors(mask, chunk);
          } catch (error) {
            if (error is TimeoutException) rethrow;
            // 单块失败不中断攻击，跳过该 chunk
            appState.log?.d('字典攻击块失败: $error');
            continue;
          }
          for (final entry in found.entries) {
            final index = entry.key;
            if (mask[index ~/ 8] & (0x80 >> (index % 8)) == 0) continue;
            final s = index ~/ 2;
            final kt = index % 2;
            _found.putIfAbsent(s, () => {})[kt] = entry.value;
            if (mounted) setState(() {});
          }
          _testedKeys += chunk.length;
          if (mounted) {
            setState(() {
              _currentSector = sector;
              _progressText =
                  '扇区 $sector / $sectorCount • 已测 $_testedKeys 个密钥';
            });
          }
        }
        _progressValue = (sector + 1) / sectorCount;
        if (mounted) setState(() {});
      }
    } finally {
      _currentSector = -1;
    }
  });

  Uint8List _buildMask(int sector) {
    final mask = Uint8List(10);
    for (var keyType = 0; keyType < 2; keyType++) {
      if (!_sectorComplete(sector) &&
          _found[sector]?.containsKey(keyType) != true) {
        final index = sector * 2 + keyType;
        mask[index ~/ 8] |= 0x80 >> (index % 8);
      }
    }
    return mask;
  }

  List<List<Uint8List>> _partition(List<Uint8List> source, int size) {
    final out = <List<Uint8List>>[];
    for (var i = 0; i < source.length; i += size) {
      out.add(source.sublist(
        i,
        i + size < source.length ? i + size : source.length,
      ));
    }
    return out;
  }

  List<int> _sortedFoundSectors() {
    final sectors = _found.keys.toList()..sort();
    return sectors;
  }

  String _foundKeyText(int sector) {
    final entry = _found[sector];
    if (entry == null) return '';
    final parts = <String>[];
    for (final keyType in entry.keys) {
      parts.add('${keyType == 0 ? 'A' : 'B'}: ${bytesToHex(entry[keyType]!)}');
    }
    return parts.join('  ');
  }

  Future<void> _exportResults() async {
    final buffer = StringBuffer('Mifare Classic 字典攻击结果\n');
    buffer.writeln('UID: ${_uidController.text.trim().toUpperCase()}');
    buffer.writeln('字典: ${_dictionary?.name ?? '—'}');
    buffer.writeln('共找到 ${_found.length} 个扇区密钥\n');
    final sectors = _found.keys.toList()..sort();
    for (final sector in sectors) {
      final entry = _found[sector]!;
      buffer.writeln('扇区 $sector:');
      for (final keyType in entry.keys) {
        buffer.writeln(
          '  ${keyType == 0 ? 'A' : 'B'} key: ${bytesToHex(entry[keyType]!)}',
        );
      }
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('结果已复制到剪贴板（共 ${_found.length} 个扇区）')),
    );
  }

  Future<void> _importDictionary() async {
    await showDialog(
      context: context,
      builder: (context) => DictionaryEditMenu(
        dictionary: Dictionary(name: '', folderId: null),
        isNew: true,
      ),
    );
    if (mounted) {
      _refreshSavedCards();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<ChameleonGUIState>();
    final connected = appState.communicator != null;
    final dictionaries = appState.sharedPreferencesProvider
        .getDictionaries(keyLength: 12);
    final usableDictionaries =
        dictionaries.where((d) => d.keys.any((k) => k.length == 6)).toList();
    final selectedDictionary = _dictionary ?? usableDictionaries.firstOrNull;
    final matchedCards = _savedCards
        .where((card) =>
            card.uid.toUpperCase() ==
            _uidController.text.trim().replaceAll(' ', '').toUpperCase())
        .toList();

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('字典攻击')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _uidController,
                          decoration: const InputDecoration(
                            labelText: '卡片 UID',
                            border: OutlineInputBorder(),
                            suffixIcon: Icon(Icons.nfc),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: _busy || !connected || _scanning
                            ? null
                            : _scan,
                        icon: _scanning
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.nfc),
                        label: const Text('读卡'),
                      ),
                    ],
                  ),
                  if (matchedCards.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      '卡库匹配: ${matchedCards.first.name} (${matchedCards.first.uid})',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<Dictionary>(
                          initialValue: selectedDictionary,
                          decoration: const InputDecoration(
                            labelText: '字典',
                            border: OutlineInputBorder(),
                          ),
                          items: usableDictionaries
                              .map(
                                (dict) => DropdownMenuItem(
                                  value: dict,
                                  child: Text(
                                    '${dict.name} (${dict.keys.where((k) => k.length == 6).length})',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _busy
                              ? null
                              : (dict) => setState(() => _dictionary = dict),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: '导入新字典',
                        icon: const Icon(Icons.file_download),
                        onPressed: _busy ? null : _importDictionary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: customCardButtonStyle(appState),
                        onPressed: _busy ||
                                !connected ||
                                selectedDictionary == null
                            ? null
                            : _attack,
                        icon: const Icon(Icons.play_arrow),
                        label: Text(_busy ? '攻击中…' : '开始攻击'),
                      ),
                      if (_found.isNotEmpty) ...[
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _exportResults,
                          icon: const Icon(Icons.copy),
                          label: const Text('导出结果'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy || _remainingSectors() == 0
                              ? null
                              : _attack,
                          icon: const Icon(Icons.skip_next),
                          label: Text(
                            _remainingSectors() > 0
                                ? '继续攻击其他扇区 (${_remainingSectors()})'
                                : '全部完成',
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_busy) ...[
                    Text(
                      _progressText.isEmpty
                          ? '正在准备攻击…'
                          : '${_progressText} • 速度 ${_speedText()} keys/s • 预计剩余 ${_etaText()}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: _progressValue),
                    const SizedBox(height: 4),
                    Text(
                      '已找到 ${_found.length} 个扇区密钥',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _found.isEmpty
                  ? const Center(child: Text('尚未找到密钥'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: _found.length,
                      itemBuilder: (context, index) {
                        final sector = _sortedFoundSectors()[index];
                        return Card(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          child: ListTile(
                            leading: const Icon(Icons.password, size: 20),
                            title: Text('扇区 $sector'),
                            subtitle: Text(_foundKeyText(sector)),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}