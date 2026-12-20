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

## 本模块的做法

1. **属性注入**：开机早期（`post-fs-data`，早于 `mi_connect_service` / `com.android.nfc` 启动）用 Magisk `resetprop -n` 注入 `ro.vendor.nfc.mitouch=1`，`service.sh` 兜底重申。
2. **sepolicy 放行**（v1.2.0 新增，v1.2.1 加固）：模块内 `sepolicy.rule` 写入 `allow nfc vendor_default_prop file { read getattr map open }`，由 Magisk 在开机早期注入 sepolicy，使 NFC HAL 能读到门控属性——这一步让碰一碰真正打通，无需手动重启 NFC。注意：部分 Magisk fork（实测 `0972f67d-alpha`）**不会自动加载** `sepolicy.rule`，故 `post-fs-data.sh` 会主动 `magiskpolicy --live` 应用同一规则（幂等），保证所有版本开机即生效。
3. **开关状态**：`service.sh` 首次安装后置 `mishare_near_share=1`（之后尊重用户手动设置），触发 `NfcMiTouchUtils` 状态机进入 mitouch 模式。

**不修改 `/system` / `/vendor` / `/product` 任何文件**（这些分区在 alioth 上是 erofs 只读，也无法 remount），只操作运行时属性表、`settings` 与 sepolicy 规则，卸载并重启即可完全还原。
