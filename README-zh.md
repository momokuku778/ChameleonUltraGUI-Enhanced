# ChameleonUltra GUI 重制版（试验构建）

基于 [GameTec-live/ChameleonUltraGUI](https://github.com/GameTec-live/ChameleonUltraGUI) (MIT) 的分叉工程。
在开源底座上完整移植了商业版 2.6.0 的全量功能（电子围栏、自动切卡、100 卡槽管理），并去掉全部付费限制。

## 相对商业版 2.6.0 保留并增强的功能

| 商业版功能 | 状态 |
|---|---|
| 电子围栏（GeoFence） | 已移植：围栏命中自动还原卡槽卡片 |
| 自动切卡（Auto Card Switch） | 已移植：检测卡片自动切槽，可暂停 |
| 卡槽管理（最多 100 槽位） | 已移植：批量启停/移动/删除/导入导出 |
| 读卡 / 写卡 / 字典 / 备份 | 开源版已有，保留 |
| 批量读卡（新） | 增强：新增批量模式 |
| 卡库搜索筛选 / 卡片对比 / 字典攻击（新） | 增强：新增 |
| 付费激活 / 试用倒计时 / 商店页 | **已移除**（源码级不存在） |

## 试验构建标识（与正式版共存安装）

- **包名**：`io.chameleon.ultra.trial`，与商业版 `io.chameleon.ultra2` 不冲突，可同时安装
- **图标**：卡通变色龙（深绿圆角底 + 螺旋尾巴大眼变色龙）
- **签名**：独立密钥 `android/trial.keystore`，`android/key.properties` 已就位，release 构建自动签名

## 构建

```bash
flutter pub get
flutter gen-l10n
flutter build apk --release
```

产物：`build/app/outputs/flutter-apk/app-release.apk`，直接安装即可。