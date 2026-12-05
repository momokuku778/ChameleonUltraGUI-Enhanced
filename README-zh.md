# ChameleonUltra GUI 重制版（试验构建）

基于 [GameTec-live/ChameleonUltraGUI](https://github.com/GameTec-live/ChameleonUltraGUI) (MIT) 的分叉工程。
在你的 2.6.0 商业版基础上，去掉了付费门闸（源码级），重做了 UI，并新增四个功能。

## 试验构建标识（与正式版共存安装）

- **包名**：`io.chameleon.ultra.trial`，与商业版 `io.chameleon.ultra2`、旧补丁版 `io.chameleon.ultra` 均不冲突，可同时安装
- **图标**：卡通变色龙（深绿圆角底 + 螺旋尾巴大眼变色龙），已替换全部 mipmap 密度与自适应图标
- **签名**：新建独立密钥 `android/trial.keystore`（RSA-2048），`android/key.properties` 已就位，release 构建自动用该密钥签名

## 与原版差异

### 去限制
- 原版 `app_activation_*` 试用/激活门闸在 2.6.0 商业分叉里；本工程回到 MIT 上游源码，**不编译任何激活代码**，无闪退、无门闸、无需补丁。

### UI 重设计
- **响应式导航**：宽屏（≥720px）保留侧边栏；手机自动切为底部导航（首页/卡库/读卡/写卡/更多），「更多」菜单收纳槽位管理、插件、设置、调试
- **主题**：卡片圆角 16、无阴影描边、按钮统一圆角 12、明暗双模式保留用户自选种子色
- **界面语言**：上游 i18n 自带简体中文（app_zh.arb），设置中切换

### 新功能
1. **卡库增强**：实时搜索（UID/名称）、类型筛选 chips（全部/M1/M1U/NTAG/T55xx/其他）、多选模式（全选/批量删除/批量导出 JSON）
2. **批量读卡**：读卡页开关「批量模式」，连续读多张自动存档，计数器 + 换卡提示，一次扫描失败自动重试
3. **字典攻击增强**：实时进度（当前扇区、已测 key、速度 keys/s、预计剩余），找到密钥立即高亮 + 导出结果，支持从卡库选卡或现场读卡
4. **卡片对比工具**：从卡库选两张卡，逐 block hex 差异高亮，顶部摘要（总量/差异数/相同率）

## 构建

需要 Flutter ≥ 3.47 / Dart ≥ 3.13（与 pubspec 一致）。

```bash
git clone <本仓库>
cd chameleonultragui
flutter pub get
flutter gen-l10n          # 生成 i18n（首次或 arb 改动后）
flutter build apk --release
```

产物：`build/app/outputs/flutter-apk/app-release.apk`。

`android/key.properties` 已配置好试验密钥，release 构建无需任何额外操作即完成签名。

## GitHub Actions 云端构建（免装 Flutter）

工作目录推送到 GitHub 后推送到 `main` 分支即自动触发构建（约 10 分钟），
APK 会自动附加到仓库的 **Releases → Development release**（dev）页面直接下载：

```bash
cd ChameleonUltraGUI-main
git remote add origin git@github.com:<你的用户名>/<仓库名>.git
git push -u origin main
```

建议把仓库设为 **public**，云端构建不消耗计费额度。

## 注意
- 本工程是上游 v1.4.0 基底；2.6.0 商业分叉里的娱乐页/商店页上游没有，未包含
- 字典攻击走桥接 `mf1CheckKeysOfSectors`，对芯片固件版本有要求（Gen3/Gen4 均支持）