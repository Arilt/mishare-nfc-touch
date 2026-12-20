# 使用说明

> 快速开始见 [README](../README.md)。本文补充开关行为、卸载方式与故障排查。

## 安装

1. 在 Magisk / KernelSU / APatch 管理器中安装本模块的 zip（`mishare-nfc-touch.zip`）。
2. 重启设备。
3. 打开 **设置 → 更多连接 → 设备互联 → 小米互传**，确认出现「贴贴分享」。
4. 在图库等应用点系统分享，确认分享面板出现「碰一碰」卡片；点卡片并贴近对端即可发送。

前置条件与适用范围：

- 设备已 root 并安装 Magisk（提供 `resetprop`）。已验证环境：Magisk `0972f67d-alpha`。
- 适用机型：以 Redmi K40 / `alioth` 为代表、缺 `ro.vendor.nfc.mitouch` 的 HyperOS 机型。
- 其它机型如已有该入口，无需安装。

## 开关行为

- 首次安装：`service.sh` 在开机完成后（延迟 5 秒，确保属性判定已生效）执行 `settings put system mishare_near_share 1`，并写入标记 `.mishare_touch_initialized`。
- 之后用户可在设置里自由开关，模块不会再次覆盖。
- 想重置为"首次安装"行为：删除模块目录里的 `.mishare_touch_initialized` 后重启。

## 卸载

在管理器中禁用/移除模块并重启。`uninstall.sh` 会用 `resetprop -n -d` 删除 `ro.vendor.nfc.mitouch` 属性、删除 `mishare_near_share` 设置、懒卸载 cust 特性 overlay 并清理状态目录 `/data/adb/mishare_nfc_touch_state`，重启后恢复原状。

## 关于 NFC APK 版本（v1.3.0 说明）

- 模块**不内置、不替换**任何厂商 APK，也不要求关闭 ZygiskNext 的排除列表 / 白名单隐藏策略；`denylist_enforce` 保持你原本的配置即可。
- 系统 NFC 为 v16 的机型（如 alioth 原厂）也能成功发送：日志里可能出现 `AbstractMethodError: startMtaIntent(int)` 及 `com.android.nfc` 重启，属于已知现象，lyra 侧会通过 `startWaitTransmit` 重试把流程接上，发送通常需要 10~13 秒，请耐心等待提示窗出现并保持贴近。
- 若系统 NFC 为 v17（或自备并已通过其他模块覆盖），则不再出现该报错、不崩 NFC 进程，发送约 2 秒完成。这属于可选优化，与本模块无关。

## 故障排查

### 入口仍不出现

确认模块已启用且 `post-fs-data.sh` 执行成功。注意 `ro.vendor.*` 属性普通 shell 因 SELinux 读不到，需 root 上下文或看 kmsg：

```sh
adb shell 'su -c "getprop ro.vendor.nfc.mitouch"'   # 应为 1
adb shell 'su -c "dmesg | grep mishare_nfc_touch"'  # 应有 set ro.vendor.nfc.mitouch=1
```

也可看判定日志确认为 true：

```sh
adb logcat -d | grep lyra-NfcHelperTag   # 应见 MiNfcAdapter init suc / submitNfcInit ret:0
```

手动测试（临时生效，重启失效）：

```sh
adb shell 'su -c "resetprop -n ro.vendor.nfc.mitouch 1; am force-stop com.xiaomi.mi_connect_service; am force-stop com.miui.mishare.connectivity"'
```

执行后重开设置页。

### 分享面板没有「碰一碰」卡片 / 没有提示窗

确认 cust 特性 overlay 已挂载并生效：

```sh
adb shell 'su -c "cat /mi_ext/product/etc/cust_features/device_features.xml"'   # 应含 mishare_support_tapshare=true
adb shell 'su -c "ls -laZ /mi_ext/product/etc/cust_features/"'                  # 标签应为 system_file
adb shell 'su -c "dmesg | grep mishare_nfc_touch"'                               # 应有 cust feature overlay mounted
adb logcat -d | grep -E "isDeviceSupportTapShare|is device support tap share"    # 应为 true
```

若日志为 `false` 且 `dmesg` 里出现 `avc: denied { search }`（`tcontext=adb_data_file`），说明状态目录的 SELinux 标签未修正，可手动执行
`adb shell 'su -c "chcon -R u:object_r:system_file:s0 /data/adb/mishare_nfc_touch_state"'` 后重启。
若 `post-fs-data.sh` 日志显示 `cust feature already present, skip overlay`，说明 ROM 已自带该文件，无需本模块介入。

### 发送时等待较久 / 日志里有 AbstractMethodError

见上文「关于 NFC APK 版本」：v16 下属已知现象，等待约 10~13 秒即可完成；不表示模块失效。

### 开关是关的

进入「贴贴分享」二级页手动打开；或删除 `.mishare_touch_initialized` 重启让它重新置 1。

### 更新检测不到

确认 `module.prop` 里的 `updateJson` URL 可访问，且仓库 `update.json` 存在。详见[自动更新](updates.md)。
