import 'package:chameleonultragui/helpers/geo_fence_runtime.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// GeoFence page: edit fences, configure restore behaviour.
///
/// Behaviour ported from the commercial 2.6.0 build:
/// fences are stored in SharedPreferences key `geo_fences`, restore seconds in
/// `geo_fence_slot_restore_sec_v1`, restore slot names in
/// `geo_fence_slot_names`, hit caching in `geo_fence_cache_enable` and the
/// one-time guide banner in `geo_fence_bg_guide_done_v1`. When the device
/// enters a fence, the linked card slots are restored to the device and the
/// caller is notified through [GeoFenceRuntime.checkNow]'s onHit hook.
class GeoFencePage extends StatefulWidget {
  const GeoFencePage({super.key});

  @override
  State<GeoFencePage> createState() => _GeoFencePageState();
}

class _GeoFencePageState extends State<GeoFencePage> {
  final GeoFenceRuntime _runtime = GeoFenceRuntime();

  List<GeoFence> _fences = [];
  int _restoreSec = GeoFenceRuntime.kDefaultRestoreSec;
  List<String> _slotNames = [];
  bool _cacheEnable = true;
  bool _bgGuideDone = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _runtime.loadAll();
    if (!mounted) {
      return;
    }
    setState(() {
      _fences = _runtime.fences;
      _restoreSec = _runtime.restoreSec;
      _slotNames = _runtime.slotNames;
      _cacheEnable = _runtime.cacheEnable;
      _bgGuideDone = _runtime.bgGuideDone;
      _loading = false;
    });

    // Position-based check runs after build; the main thread integration can
    // pass a real GPS position here later. Without a position source the
    // check is skipped, keeping the hook ready for wiring.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runtime.checkNow(onHit: _onFenceHit);
    });
  }

  void _onFenceHit(String fenceName) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('围栏命中：$fenceName，卡片已还原'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _saveFences(List<GeoFence> fences) async {
    await _runtime.saveGeoFenceData(fences);
    if (!mounted) {
      return;
    }
    setState(() {
      _fences = _runtime.fences;
    });
  }

  Future<void> _deleteFence(GeoFence fence) async {
    final List<GeoFence> updated =
        _fences.where((f) => f.name != fence.name).toList();
    await _saveFences(updated);
    _runtime.clearHitCache(fence.name);
  }

  Future<void> _editFence(GeoFence? fence) async {
    final bool isNew = fence == null;
    final GeoFence draft = isNew
        ? GeoFence(name: '', lat: 39.9042, lng: 116.4074, radiusM: 200)
        : fence;

    final TextEditingController nameController =
        TextEditingController(text: draft.name);
    final TextEditingController latController =
        TextEditingController(text: _formatCoord(draft.lat));
    final TextEditingController lngController =
        TextEditingController(text: _formatCoord(draft.lng));
    double radius = draft.radiusM;
    bool enabled = draft.enabled;
    String shape = draft.shape == 'polygon' || draft.shape == 'rect'
        ? draft.shape
        : 'radius';
    List<LatLng> draftPts = draft.points
        .map((p) => LatLng(p[0], p[1]))
        .toList();
    final MapController mapController = MapController();

    final List<String> errors = [];

    Future<void> locateCurrent(
        BuildContext dialogContext, StateSetter setDialogState) async {
      try {
        if (!await Geolocator.isLocationServiceEnabled()) {
          if (dialogContext.mounted) {
            ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(content: Text('请先开启系统的定位服务')));
          }
          return;
        }
        LocationPermission permission =
            await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied) {
          if (dialogContext.mounted) {
            ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(
                    content:
                        Text('定位权限被拒绝，请在系统设置中允许本应用定位')));
          }
          return;
        }
        if (permission == LocationPermission.deniedForever) {
          if (dialogContext.mounted) {
            ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(
                    content: Text(
                        '定位权限被永久拒绝，请到系统设置中允许本应用定位后重试')));
          }
          return;
        }
        final Position pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 12)));
        setDialogState(() {
          latController.text = _formatCoord(pos.latitude);
          lngController.text = _formatCoord(pos.longitude);
          if (shape != 'radius') {
            draftPts = [LatLng(pos.latitude, pos.longitude)];
          }
        });
        mapController.move(LatLng(pos.latitude, pos.longitude), 15);
      } catch (e) {
        if (dialogContext.mounted) {
          ScaffoldMessenger.of(dialogContext).showSnackBar(
              SnackBar(content: Text('定位失败：$e')));
        }
      }
    }

    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            final bool radiusMode = shape == 'radius';
            final LatLng center = LatLng(
              _parseCoord(latController.text) ?? draft.lat,
              _parseCoord(lngController.text) ?? draft.lng,
            );
            List<LatLng> previewShape = [];
            if (shape == 'rect' && draftPts.length >= 2) {
              final LatLng a = draftPts[0];
              final LatLng b = draftPts[1];
              previewShape = [
                a,
                LatLng(a.latitude, b.longitude),
                b,
                LatLng(b.latitude, a.longitude),
              ];
            } else if (shape == 'polygon' && draftPts.length >= 3) {
              previewShape = List.of(draftPts);
            }
            return AlertDialog(
              title: Text(isNew ? '添加围栏' : '编辑围栏'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: '名称',
                        hintText: '例如：家、公司',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('圆形半径'),
                          selected: radiusMode,
                          onSelected: (v) {
                            if (v) {
                              setDialogState(() {
                                shape = 'radius';
                              });
                            }
                          },
                        ),
                        ChoiceChip(
                          label: const Text('矩形'),
                          selected: shape == 'rect',
                          onSelected: (v) {
                            if (v) {
                              setDialogState(() {
                                shape = 'rect';
                                draftPts = [];
                              });
                            }
                          },
                        ),
                        ChoiceChip(
                          label: const Text('多边形'),
                          selected: shape == 'polygon',
                          onSelected: (v) {
                            if (v) {
                              setDialogState(() {
                                shape = 'polygon';
                                draftPts = [];
                              });
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 240,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: FlutterMap(
                          mapController: mapController,
                          options: MapOptions(
                            initialCenter: center,
                            initialZoom: 15,
                            onTap: (tapPosition, point) {
                              setDialogState(() {
                                if (!radiusMode) {
                                  draftPts = [...draftPts, point];
                                  latController.text =
                                      _formatCoord(point.latitude);
                                  lngController.text =
                                      _formatCoord(point.longitude);
                                } else {
                                  latController.text =
                                      _formatCoord(point.latitude);
                                  lngController.text =
                                      _formatCoord(point.longitude);
                                }
                              });
                            },
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://webrd0{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}',
                              subdomains: const ['1', '2', '3', '4'],
                              userAgentPackageName:
                                  'com.chameleonultra.gui',
                            ),
                            if (radiusMode)
                              CircleLayer(
                                circles: [
                                  CircleMarker(
                                    point: center,
                                    radius: radius,
                                    useRadiusInMeter: true,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withValues(alpha: 0.15),
                                    borderColor:
                                        Theme.of(context).colorScheme.primary,
                                    borderStrokeWidth: 2,
                                  ),
                                ],
                              )
                            else if (previewShape.isNotEmpty)
                              PolygonLayer(
                                polygons: [
                                  Polygon(
                                    points: previewShape,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withValues(alpha: 0.15),
                                    borderColor:
                                        Theme.of(context).colorScheme.primary,
                                    borderStrokeWidth: 2,
                                  ),
                                ],
                              ),
                            MarkerLayer(
                              markers: draftPts
                                  .map((p) => Marker(
                                        point: p,
                                        width: 20,
                                        height: 20,
                                        child: const Icon(Icons.location_on,
                                            color: Colors.red, size: 20),
                                      ))
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.tonalIcon(
                        onPressed: () => locateCurrent(
                            dialogContext, setDialogState),
                        icon: const Icon(Icons.my_location, size: 18),
                        label: const Text('定位到当前位置'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: latController,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    signed: true, decimal: true),
                            decoration: const InputDecoration(
                              labelText: '中心纬度（微调）',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: lngController,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    signed: true, decimal: true),
                            decoration: const InputDecoration(
                              labelText: '中心经度（微调）',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (radiusMode)
                      Text(
                        '在地图上点按选择围栏中心，拖动滑块调半径。',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Colors.grey),
                      )
                    else
                      Text(
                        '在地图上按顺序点按添加围栏顶点（矩形 2 个，多边形至少 3 个）。',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Colors.grey),
                      ),
                    if (!radiusMode) ...[
                      const SizedBox(height: 8),
                      Text('已添加 ${draftPts.length} 个顶点'),
                    ],
                    if (radiusMode) ...[
                      const SizedBox(height: 16),
                      Text('半径：${radius.round()} 米'),
                      Slider(
                        value: radius,
                        min: 50,
                        max: 2000,
                        divisions: 39,
                        label: '${radius.round()} 米',
                        onChanged: (double value) {
                          setDialogState(() {
                            radius = value;
                          });
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('启用此围栏'),
                      value: enabled,
                      onChanged: (bool value) {
                        setDialogState(() {
                          enabled = value;
                        });
                      },
                    ),
                    if (errors.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        errors.join('\n'),
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () {
                    errors.clear();
                    final String name = nameController.text.trim();
                    if (name.isEmpty) {
                      errors.add('请填写围栏名称');
                    }
                    final double? lat = _parseCoord(latController.text);
                    final double? lng = _parseCoord(lngController.text);
                    if (lat == null) {
                      errors.add('纬度格式不正确');
                    }
                    if (lng == null) {
                      errors.add('经度格式不正确');
                    }
                    if (lat != null && (lat < -90 || lat > 90)) {
                      errors.add('纬度需在 -90 到 90 之间');
                    }
                    if (lng != null && (lng < -180 || lng > 180)) {
                      errors.add('经度需在 -180 到 180 之间');
                    }
                    if (shape == 'rect' && draftPts.length < 2) {
                      errors.add('矩形围栏需要至少 2 个顶点');
                    }
                    if (shape == 'polygon' && draftPts.length < 3) {
                      errors.add('多边形围栏需要至少 3 个顶点');
                    }
                    if (errors.isNotEmpty) {
                      setDialogState(() {});
                      return;
                    }

                    final GeoFence saved = GeoFence(
                      name: name,
                      shape: shape,
                      lat: lat!,
                      lng: lng!,
                      radiusM: radius,
                      points: draftPts
                          .map((p) => [p.latitude, p.longitude])
                          .toList(),
                      enabled: enabled,
                    );

                    final List<GeoFence> updated;
                    if (isNew) {
                      updated = [..._fences, saved];
                    } else {
                      updated = _fences
                          .map((f) => f.name == saved.name ? saved : f)
                          .toList();
                    }
                    Navigator.of(dialogContext).pop();
                    _saveFences(updated);
                  },
                  child: Text(isNew ? '添加' : '保存'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _saveRestoreSec() async {
    final TextEditingController controller =
        TextEditingController(text: _restoreSec.toString());
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('命中后还原延迟'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: '还原秒数',
              hintText: '进入围栏后等待多少秒再还原',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final int? parsed = int.tryParse(controller.text.trim());
                final int value =
                    parsed == null ? GeoFenceRuntime.kDefaultRestoreSec : parsed;
                Navigator.of(dialogContext).pop();
                _runtime.saveRestoreSec(value);
                setState(() {
                  _restoreSec = _runtime.restoreSec;
                });
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveSlotNames() async {
    final TextEditingController controller =
        TextEditingController(text: _slotNames.join(','));
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('关联卡槽'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: '卡槽名（逗号分隔）',
              hintText: '对应卡槽管理页中的槽名',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final List<String> names = controller.text
                    .split(',')
                    .map((String e) => e.trim())
                    .where((String e) => e.isNotEmpty)
                    .toList();
                Navigator.of(dialogContext).pop();
                _runtime.saveSlotNames(names);
                setState(() {
                  _slotNames = _runtime.slotNames;
                });
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _dismissGuide() async {
    await _runtime.markBgGuideDone();
    if (!mounted) {
      return;
    }
    setState(() {
      _bgGuideDone = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('电子围栏'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (!_bgGuideDone) _buildGuideBanner(),
          _buildConfigCard(),
          const SizedBox(height: 16),
          _buildFenceList(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editFence(null),
        icon: const Icon(Icons.add_location_alt),
        label: const Text('添加围栏'),
      ),
    );
  }

  Widget _buildGuideBanner() {
    return _FrostCard(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.travel_explore,
                color: Colors.green.shade600, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '围栏功能说明',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '在地图上圈出一个位置（如家），设备回到围栏范围内时，'
                    '会自动把关联卡槽里的卡片数据还原到设备并提示。'
                    '可在卡槽管理页确认槽名是否填写完整。',
                    style: TextStyle(height: 1.4),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: _dismissGuide,
              icon: const Icon(Icons.close),
              tooltip: '关闭引导',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConfigCard() {
    return _FrostCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune, color: Colors.green.shade600, size: 20),
                const SizedBox(width: 8),
                Text('围栏配置',
                    style:
                        Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            )),
              ],
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('命中后还原延迟'),
              subtitle: Text('$_restoreSec 秒'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _saveRestoreSec,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('关联卡槽'),
              subtitle: Text(
                _slotNames.isEmpty ? '未配置' : _slotNames.join('、'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _saveSlotNames,
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('命中缓存'),
              subtitle: const Text('避免围栏内重复触发还原'),
              value: _cacheEnable,
              onChanged: (bool value) async {
                await _runtime.saveGeoFenceEnable(value);
                if (!mounted) {
                  return;
                }
                setState(() {
                  _cacheEnable = _runtime.cacheEnable;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFenceList() {
    if (_fences.isEmpty) {
      return _FrostCard(
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 40, horizontal: 16),
          child: Column(
            children: [
              Icon(Icons.location_on_outlined, size: 40, color: Colors.green),
              SizedBox(height: 12),
              Text('还没有围栏，点击「添加围栏」创建第一个'),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('围栏列表',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  )),
        ),
        for (final fence in _fences) _buildFenceCard(fence),
      ],
    );
  }

  Widget _buildFenceCard(GeoFence fence) {
    return _FrostCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.home_work,
                color: fence.enabled ? Colors.green.shade600 : Colors.grey),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          fence.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 16),
                        ),
                      ),
                      Switch(
                        value: fence.enabled,
                        onChanged: (bool value) {
                          final List<GeoFence> updated = _fences
                              .map((f) => f.name == fence.name
                                  ? GeoFence(
                                      name: f.name,
                                      lat: f.lat,
                                      lng: f.lng,
                                      radiusM: f.radiusM,
                                      enabled: value,
                                    )
                                  : f)
                              .toList();
                          _saveFences(updated);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_formatCoord(fence.lat)}, ${_formatCoord(fence.lng)}',
                    style: TextStyle(
                        color: Colors.grey.shade600, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '半径 ${fence.radiusM.round()} 米'
                    '${fence.enabled ? '' : '（已停用）'}',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _editFence(fence),
              icon: const Icon(Icons.edit_outlined),
              tooltip: '编辑',
            ),
            IconButton(
              onPressed: () => _deleteFence(fence),
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              tooltip: '删除',
            ),
          ],
        ),
      ),
    );
  }

  static String _formatCoord(double value) =>
      value.toStringAsFixed(6);

  static double? _parseCoord(String text) {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return double.tryParse(trimmed);
  }
}

/// Frosted light card: rounded 16 with a subtle shadow.
class _FrostCard extends StatelessWidget {
  const _FrostCard({this.margin = EdgeInsets.zero, required this.child});

  final EdgeInsets margin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
    );
  }
}