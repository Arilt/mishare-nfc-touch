# 工作原理与诊断过程

> 本文说明「贴贴分享」入口为何在部分 HyperOS 机型上缺失，以及本模块为何选择 `ro.vendor.nfc.mitouch` 作为门控属性。

## 背景

在 Redmi K40（代号 `alioth`，`M2012K11AC`）上实测发现：HyperOS 4.0 设置中「设备互联 → 小米互传」页**没有**「贴贴分享」条目，而小米 14（`houji`）有。

对比环境（均为 HyperOS 4.0 / Android 17）：

| 设备 | 型号 | OS 构建 | NFC app |
|---|---|---|---|
| alioth | M2012K11AC | OS4.0.6.0.XPCCNXM | v16 |
| houji | 小米 14 / 23127PN0CC | OS4.0.2.0.XNCCNXM | v17 |

## 逐层排查结论

1. **不是版本问题**：两机的 `com.miui.mishare.connectivity`（MIShare）与 `NQNfcNci`（NFC）APK 里都完整编译了 tapshare / mitouch 代码，功能代码都在。小米互传 5.4.1 与 5.5.2 都含相同入口逻辑。
2. **真正的判定方**是 `com.xiaomi.mi_connect_service` 里的 `lyra-NfcHelper`（日志 tag `lyra-NfcHelperTag`），它调用 `isDeviceSupportedTapShare` / `isMiTouchSupported`，读取 vendor 属性 **`ro.vendor.nfc.mitouch`**。
3. **决定性门控**就是这一个属性：
   - `houji` 通过 `/product/etc/cust_features/device_features.xml` 里的
     `<float name="nfc_mitouch_version">1</float>` 与 `<bool name="mishare_support_tapshare">true</bool>`
     间接让该 vendor 属性就绪；
   - `alioth` 的 `/product/etc/device_features/alioth.xml` 里没有这两项 → 属性为空 → 判定"不支持" → 入口隐藏。

## 判定日志（实测）

```text
# alioth 缺失该属性时：
I/lyra-NfcHelperTag: current device support tapshare: false
W/lyra-NfcHelperTag: MiNfcAdapter is not supported
I/lyra-NfcHelperTag: submitNfcInit ret:3501001

# resetprop -n ro.vendor.nfc.mitouch 1 后重启 mi_connect_service：
I/lyra-NfcHelperTag: MiNfcAdapter init suc
I/lyra-NfcHelperTag: submitNfcInit ret:0
```

查看命令：

```sh
adb logcat -d | grep lyra-NfcHelperTag
```

## 归因结论

逐个增删属性并在**干净重启后**验证，决定入口显示的**唯一必需属性**是 `ro.vendor.nfc.mitouch=1`：

- `nfc_mitouch_version`（system 属性）单独设置**不能**让入口出现——这是早期误判，因为在同一会话内 force-stop 服务后内存仍有缓存，干扰了归因；
- `nfc.mitouch.share.enable` / `nfc.mitouch.target.type` / `ro.vendor.nfc.mitouch.tag` / `ro.vendor.nfc.mitouch.version` 均非必需；
- 由于 `ro.` 前缀属性无法用普通 `resetprop` 新建，须用 `resetprop -n` 绕过 property service（普通 shell 读回为空是 SELinux 所致，属性实际已写入且服务能读到）。

> **教训**：属性/feature 归因必须在干净重启后验证，同会话内的缓存会得出错误结论。

## 双层门控：为什么 v1.1.0「有入口但碰一碰跳 404」

v1.1.0 注入属性后，设置页入口出现了，但碰一碰仍退化为普通 NDEF URI，接收端用浏览器打开 `g.hyperconnect.mi.com/...` 得到 404。原因是一个属性被两个消费方读取，而两者权限不同：

| 门控层 | 消费方 | SELinux 域 | 读 `ro.vendor.nfc.mitouch` |
|---|---|---|---|
| ① 入口显示 | `com.xiaomi.mi_connect_service`（lyra-NfcHelper） | `system_app` | 可读 → 入口显示 ✅ |
| ② 碰一碰传输 | `com.android.nfc` 内的 `libsn100nfc-nci.so`（`is_mitouch_supported`） | `u:r:nfc:s0` | **无权读** → 退化 ❌ |

关键在属性的 SELinux context：property_contexts 中 `ro.vendor.nfc.` 声明为 `vendor_nfc_mi_prop`，但 `resetprop` 是绕过 property service 直接写属性表的，无法套用该 context，被标记为 `vendor_default_prop`。而系统原生 sepolicy 只放行 nfc 域读 `nfc_prop`，于是 NFC HAL 判定失败：

```text
# 未放行时（v1.1.0）
W/libc       : Access denied finding property "ro.vendor.nfc.mitouch"
I/libnfc_nci : ret:5, mitouch_prop:false          # 不写小米专有 NDEF 记录 → 浏览器 404

# 放行 sepolicy + 重启 NFC 后（v1.2.0）
I/libnfc_nci : ret:1, mitouch_support_prop:1
I/libnfc_nci : ret:4, mitouch_prop:true           # 写入小米专有记录 → 触发碰一碰互传
D/NfcMiTouchUtils: setTargetType to 1
D/NfcMiTouchUtils: enableMitouchConfig
D/NfcMiTouchUtils: send state:STATE_ON to mi connect service
```

判定通过后，`NfcMiTouchUtils` 状态机会自行完成 `enableMitouchConfig`（写 `nfc.mitouch.share.enable` / `target.type`、更新 hyperconnect oneHop 接收 URL），无需本模块手动设置——后者反而会被其 `disableMitouchConfig` 回写覆盖。

诊断命令：

```sh
adb logcat -d | grep -iE "mitouch_prop|mitouch_support_prop|Access denied finding property.*mitouch|NfcMiTouchUtils"
```

## 第三层门控：cust 特性 `mishare_support_tapshare`（v1.3.0）

属性与 sepolicy 打通后，接收方能收到文件，但**主动发送**时系统分享面板仍不出现「碰一碰」卡片、也没有提示窗/发送动画。日志给出明确证据：

```text
I/ChooserActivityStubImpl: isDeviceSupportTapShare: false
I/MiShareConnectivity: current device not support tap share!
```

反编译 `MiIntentResolver`（`ChooserActivityStubImpl.setTapSharePreviewUi`）确认判定条件为：

1. `Settings.System mishare_near_share` 为真（模块首次安装已置 1，通过）；
2. `HyperOSCustFeatureResolve.getBoolean("mishare_support_tapshare", false)` 为真（**未通过**）。

该 cust 特性由 `system_server` 内的 `HyperOSCustFeatureResolveServer` / `CustFeatureResolveHelper` 从 `/mi_ext/product/etc/cust_features/device_features.xml` 读取；alioth 的 ROM 没有该目录，默认值 false。因此卡片、`TapShareTipWindowHelper` 提示窗、发送态动画全部不触发——与 NFC APK 版本无关。

修复方式：模块携带 `cust_features/device_features.xml`，在 `post-fs-data.sh` 中把 `/mi_ext/product` 用 overlayfs 合并（lowerdir 为原目录 bind 视图，upperdir 只放该 xml），并关键性地把状态目录 `chcon -R u:object_r:system_file:s0`——否则 `/data/adb` 下的 upperdir 是 `adb_data_file`，`system_server` 会被 `avc: denied { search }`，文件对它等同于不存在。

### 关于 `AbstractMethodError` 与 NFC APK 版本

- v16 的 `NQNfcNci.apk` 未实现 v17 接口新增的 `startMtaIntent/cancelMtaIntent` 等方法，调用时会抛 `AbstractMethodError` 并让 `com.android.nfc` 崩溃重启；
- 但 lyra 侧（`OneHopShareService` → `MiNfcAdapter.startWaitTransmit`）会重试，NFC 重启后该调用（v16 即已支持）成功，状态机被拉起，最终 `send_success / isOneHop=true`；
- v17 下不再抛错、不崩进程、耗时约 2 秒；v16 下约 10~13 秒且依赖重试时序。
- 结论：**APK 版本只影响稳定性与时延，不是功能成立的必要条件**。为避免再分发厂商 APK，本模块不内置、不替换 NFC APK，也不要求改动 ZygiskNext 的排除列表策略。

## 本模块的做法

1. **属性注入**：开机早期（`post-fs-data`，早于 `mi_connect_service` / `com.android.nfc` 启动）用 Magisk `resetprop -n` 注入 `ro.vendor.nfc.mitouch=1`，`service.sh` 兜底重申。
2. **sepolicy 放行**（v1.2.0 新增，v1.2.1 加固）：模块内 `sepolicy.rule` 写入 `allow nfc vendor_default_prop file { read getattr map open }`，由 Magisk 在开机早期注入 sepolicy，使 NFC HAL 能读到门控属性——这一步让碰一碰真正打通，无需手动重启 NFC。注意：部分 Magisk fork（实测 `0972f67d-alpha`）**不会自动加载** `sepolicy.rule`，故 `post-fs-data.sh` 会主动 `magiskpolicy --live` 应用同一规则（幂等），保证所有版本开机即生效。
3. **开关状态**：`service.sh` 首次安装后置 `mishare_near_share=1`（之后尊重用户手动设置），触发 `NfcMiTouchUtils` 状态机进入 mitouch 模式。
4. **cust 特性 overlay**（v1.3.0 新增）：`post-fs-data.sh` 用 overlayfs 在 `/mi_ext/product` 上叠加一层只读视图，注入 `etc/cust_features/device_features.xml`（`mishare_support_tapshare=true`）；overlay 的 upper/work 状态目录固定在 `/data/adb/mishare_nfc_touch_state` 并 `chcon` 为 `system_file`；ROM 已自带该文件时自动跳过。`uninstall.sh` 懒卸载并清理状态目录。

**不修改 `/system` / `/vendor` / `/product` 任何真实文件**（这些分区在 alioth 上是 erofs 只读，也无法 remount），只操作运行时属性表、`settings`、sepolicy 规则与一层开机挂载的 overlay，卸载并重启即可完全还原。模块也**不内置、不替换任何厂商 APK**。
