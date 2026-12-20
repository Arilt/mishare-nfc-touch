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

## 本模块的做法

在开机早期（`post-fs-data`，早于 `mi_connect_service` 启动）用 Magisk `resetprop -n` 注入 `ro.vendor.nfc.mitouch=1`，并在 `service.sh` 中兜底重申；首次安装后自动把开关置为开启（之后尊重用户手动设置）。

**不修改 `/system` / `/vendor` / `/product` 任何文件**（这些分区在 alioth 上是 erofs 只读，也无法 remount），只操作运行时属性表与 `settings`，卸载并重启即可完全还原。
