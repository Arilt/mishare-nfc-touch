# 使用说明

> 快速开始见 [README](../README.md)。本文补充开关行为、卸载方式与故障排查。

## 安装

1. 在 Magisk / KernelSU / APatch 管理器中安装本模块的 zip（`mishare-nfc-touch.zip`）。
2. 重启设备。
3. 打开 **设置 → 更多连接 → 设备互联 → 小米互传**，确认出现「贴贴分享」。

前置条件与适用范围：

- 设备已 root 并安装 Magisk（提供 `resetprop`）。已验证环境：Magisk `0972f67d-alpha`。
- 适用机型：以 Redmi K40 / `alioth` 为代表、缺 `ro.vendor.nfc.mitouch` 的 HyperOS 机型。
- 其它机型如已有该入口，无需安装。

## 开关行为

- 首次安装：`service.sh` 在开机完成后（延迟 5 秒，确保属性判定已生效）执行 `settings put system mishare_near_share 1`，并写入标记 `.mishare_touch_initialized`。
- 之后用户可在设置里自由开关，模块不会再次覆盖。
- 想重置为"首次安装"行为：删除模块目录里的 `.mishare_touch_initialized` 后重启。

## 卸载

在管理器中禁用/移除模块并重启。`uninstall.sh` 会用 `resetprop -n -d` 删除 `ro.vendor.nfc.mitouch` 属性，并删除 `mishare_near_share` 设置，恢复原状。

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

### 开关是关的

进入「贴贴分享」二级页手动打开；或删除 `.mishare_touch_initialized` 重启让它重新置 1。

### 更新检测不到

确认 `module.prop` 里的 `updateJson` URL 可访问，且仓库 `update.json` 存在。详见[自动更新](updates.md)。
