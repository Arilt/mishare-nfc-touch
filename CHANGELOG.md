# Changelog

本文件记录所有重要变更。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循语义化版本。

## [v1.3.0] - 2026-12-20

### 修复（关键：系统分享面板「碰一碰」卡片 / 提示窗与发送状态/动画）
- 现象：v1.2.1 已能显示设置页入口、接收方也能收到碰一碰文件，但**本机主动发送**时系统分享面板不出现「碰一碰」卡片、无发送提示窗/动画，贴到对端也无法发起。
- 根因：存在**第三层门控**——cust 特性 `mishare_support_tapshare`。`ChooserActivityStubImpl.setTapSharePreviewUi` 与 `MiShareConnectivity` 调用 `HyperOSCustFeatureResolve.getBoolean("mishare_support_tapshare", false)`，其数据来自 `/mi_ext/product/etc/cust_features/device_features.xml`；alioth 的 ROM 缺失该目录，默认值为 false，因此卡片/提示窗/`TapShareTipWindowHelper` 全部不触发。
- 修复：模块新增 `cust_features/device_features.xml`（`<bool name="mishare_support_tapshare">true</bool>`），`post-fs-data.sh` 用 overlayfs 把它合并进只读的 `/mi_ext/product`：
  - lowerdir 为 `/mi_ext/product` 的 bind 视图，原有 `permissions` / `precust_theme` / `security` 等内容完整保留；upperdir 只新增该 xml；
  - 状态目录固定在 `/data/adb/mishare_nfc_touch_state`（不放模块目录，避免模块升级清空 upperdir）；
  - 必须 `chcon -R u:object_r:system_file:s0` 该状态目录，否则 upperdir 默认 `adb_data_file` 会被 `system_server` 读成 avc denied，`device_features.xml` 等同于不存在；
  - ROM 已自带该文件时自动跳过，不介入；
  - `uninstall.sh` 懒卸载 overlay 并清理状态目录。
- **与 NFC APK 版本无关**（实测结论）：v16/v17 均能成功发送。v16 下 `IMiNfcAdapter.startMtaIntent/cancelMtaIntent` 会抛 `AbstractMethodError` 并使 `com.android.nfc` 崩溃重启，但 lyra 侧 `startWaitTransmit` 重试会把状态机拉起并完成传输（耗时约 10~13 秒，依赖重试时序）。因此本模块**不内置、不替换任何小米 APK**，也不要求改动 ZygiskNext 排除列表策略。
- 验证（alioth `38858e08`，HyperOS 4.0 / Android 17）：
  - `denylist_enforce=2`（ZygiskNext 原配置）、系统 NFC 为 v16 的干净环境下，贴贴分享发送成功：
    `isDeviceSupportTapShare: true` → `MiShareConnectivity: is device support tap share: true` → `start activity for tapshare!` → `TapShareTipWindowHelper: showTipsWindow!` → `NfcMiTouchUtils: setTargetType to 5 → STATE_ON, mitouch_prop:true` → `onDeviceFound 哈基Mi 14` → `send_success / isOneHop=true / notifySdkSendResult: 0`。

## [v1.2.1] - 2026-12-20

### 修复（重要：sepolicy 规则在部分 Magisk 上不自动加载 → 重启失效）
- 现象：v1.2.0 刷入后重启失效——`sepolicy.rule` 文件在模块目录且内容正确，但 `magiskpolicy --print-rules` 查不到规则，`mitouch_support_prop:0` / `mitouch_prop:false` 照旧。
- 根因：本机 Magisk（`0972f67d-alpha`）开机时**不会自动应用**模块的 `sepolicy.rule`；手动 `magiskpolicy --live` 加同一规则则立即生效。标准 Magisk 的自动加载行为在此 fork 不可依赖。
- 修复：`post-fs-data.sh` 在 `com.android.nfc` 启动前**主动调用 `magiskpolicy --live`** 应用同一条规则（`allow nfc vendor_default_prop file { read getattr map open }`），路径依次回退 `magiskpolicy`（PATH）→ `/data/adb/magisk/magiskpolicy` → `$MAGISKTMP/magiskpolicy`。`sepolicy.rule` 保留（标准 Magisk 仍会自动加载，重复 apply 幂等）。
- 验证（alioth `38858e08`，干净重启后）：
  - `magiskpolicy --print-rules` 开机即含 `allow nfc vendor_default_prop file { read getattr map open }`；
  - `mitouch_support_prop:1` 稳定可读，`NfcMiTouchUtils` 走 `setTargetType` → `enableMitouchConfig` → `STATE_ON`，`mitouch_prop:true`；
  - 实机碰一碰传输成功：reader T4T 读到对端 URL → `notifyTransmitDone peerType:mi` → `miOneHopShare` 通道建立、文件传输完成；
  - 观察到的干扰项（非本模块问题）：`AbstractMethodError: IMiNfcAdapter.startMtaIntent(int)`（NFC APK v16 未实现 v17 接口）会让 `com.android.nfc` 崩溃重启一次，但最终状态仍为 `STATE_ON`，不影响传输。

## [v1.2.0] - 2026-12-20

### 修复（重要：打通实际碰一碰传输）
- v1.1.0 只解决了「入口显示」，**碰一碰传输仍是普通 NDEF URI**，接收端用浏览器打开一个 404 网页。根因是**双层门控**：入口层（`mi_connect_service`，system_app）能读到 `ro.vendor.nfc.mitouch`，但传输层（`com.android.nfc`，`u:r:nfc:s0`）读不到。
- **新增 `sepolicy.rule`**：放行 `allow nfc vendor_default_prop file { read getattr map open }`。`resetprop` 注入的 `ro.vendor.nfc.mitouch` 会被标记为 `vendor_default_prop`（而非 property_contexts 声明的 `vendor_nfc_mi_prop`），NFC 域默认无权读取，导致 HAL 日志 `Access denied finding property "ro.vendor.nfc.mitouch"` + `mitouch_prop:false`；放行后判定翻转为 `mitouch_support_prop:1` + `mitouch_prop:true`。
- 修正归因：`nfc.mitouch.share.enable` / `nfc.mitouch.target.type` 不手动注入——它们由 `NfcMiTouchUtils` 状态机在开关打开时自行 `enableMitouchConfig`，手动写入会被其 `disableMitouchConfig` 回写覆盖。`service.sh` 只负责首次置 `mishare_near_share=1`，之后尊重用户开关。

### 验证
- alioth（`38858e08`）：临时 `magiskpolicy --live` 加入该规则并重启 NFC 后——
  - libnfc_nci 判定由 `ret:5, mitouch_prop:false` 翻转为 `ret:4, mitouch_prop:true` / `ret:1, mitouch_support_prop:1`；
  - `NfcMiTouchUtils` 走完 `setTargetType` → `enableMitouchConfig` → `STATE_ON` → `send state:STATE_ON to mi connect service`；
  - 接管日志出现 `miOneHopShare` 通道建立、`OnHopReceiverLogic onUserConfirm accept=true`，文件 `IMG_20261220_162353.jpg`（2.2 MB）完整接收落盘。
  - 对照原生支持机型 houji（`10.0.0.134:33491`）成功链路，判定与状态机行为一致。
- 本版本将该规则固化为 `sepolicy.rule`，开机早期由 Magisk 应用，**无需再手动重启 NFC**。

## [v1.1.0] - 2026-12-20

### 修复（重要：根因修正）
- **修正门控属性**：经干净重启 + logcat 判定日志归因，确认决定「贴贴分享」入口显示的唯一必需属性是 **`ro.vendor.nfc.mitouch=1`**，而非 v1.0.0 认为的 system 属性 `nfc_mitouch_version`。
  - 判定方为 `com.xiaomi.mi_connect_service` 的 `lyra-NfcHelper`；缺失时日志为 `current device support tapshare: false` / `MiNfcAdapter is not supported` / `submitNfcInit ret:3501001`，注入后变为 `MiNfcAdapter init suc` / `submitNfcInit ret:0`。
  - v1.0.0 的归因受同会话服务内存缓存干扰，重启后入口会消失；本版本在**重启后纯净状态**下验证入口稳定出现且开关为「已开启」。
- `post-fs-data.sh` / `service.sh`：改用 `resetprop -n ro.vendor.nfc.mitouch 1`（`ro.` 属性须 `-n` 绕过 property service）。
- `uninstall.sh`：改用 `resetprop -n -d ro.vendor.nfc.mitouch` 删除门控属性。
- `service.sh`：将首次开启开关的延时调整到 boot_completed 之后 5 秒，确保属性判定已生效、`mishare_near_share=1` 不会被守护服务回写。
- 更新 `README.md`、`module.prop` 描述中的属性名与原理说明，补充判定日志与"干净重启后验证"的归因提示。

### 验证
- alioth（`38858e08`，HyperOS 4.0 / Android 17、Magisk `0972f67d-alpha`）：清空所有注入属性后重装本版本并重启——
  `ro.vendor.nfc.mitouch=1` 由 post-fs-data 自动注入（kmsg 有记录），`mishare_near_share=1` 由 service.sh 自动开启，设置页「贴贴分享」入口与"已开启"状态稳定出现。

## [v1.0.0] - 2026-12-20

### 新增
- 首个版本。
- `post-fs-data.sh`：开机早期通过 Magisk `resetprop` 注入 `nfc_mitouch_version=1`，恢复「小米互传 → 贴贴分享」入口（仅运行时属性，不改系统分区）。
- `service.sh`：开机完成后兜底重申属性；首次安装自动置 `mishare_near_share=1` 并写标记，之后尊重用户手动开关。
- `customize.sh`：安装提示与脚本权限修正。
- `uninstall.sh`：卸载时删除注入的属性与设置，完全还原。
- `update.json` + `module.prop` 的 `updateJson`：支持管理器内自动检测 GitHub 更新。
- `scripts/build_module.py`：从 `VERSION` 构建 zip（保留 .sh 可执行位、生成 SHA256SUMS）。
- `.github/workflows/build-release.yml`：tag 推送/手动触发自动构建、发版、刷新 `update.json`。

### 构建修复（同日）
- `build_module.py`：ZIP 条目显式使用 Unix 属性（`create_system=3`），避免 Windows 下 DOS 属性导致 Magisk 解压器跳过脚本。
- `customize.sh`：显式为 `post-fs-data.sh` / `service.sh` / `uninstall.sh` 设置 0755 可执行位。
- 已验证：刷入后重启模块自动激活（注：v1.0.0 的门控属性选择后被证明有误，见 v1.1.0）。

### 说明
- 适用：Redmi K40 / `alioth`（`M2012K11AC`）等缺少该 feature 的 HyperOS 机型；已验证于 HyperOS 4.0 / Android 17、Magisk `0972f67d-alpha`。
