# MiShare NFC Touch Share Enabler

一个 Magisk 模块，为缺少 `nfc_mitouch_version` 特性的 HyperOS 机型恢复「小米互传 → 贴贴分享」入口。

> 贴贴分享 = 两台设备背部 NFC 区域贴近即可快速分享照片/文件/WLAN 密码等，见
> [Xiaomi HyperConnect ab0018](https://hyperos.mi.com/continuity/abilities/ab0018)。
> 本模块**不会**编译任何功能代码，只补上决定入口是否显示的 feature 属性。

---

## 背景与原理

在 Redmi K40（代号 `alioth`，`M2012K11AC`）上实测发现：HyperOS 4.0 设置中「设备互联 → 小米互传」页**没有**「贴贴分享」条目，而小米 14（`houji`）有。

逐层排查结论：

1. **不是版本问题**：两机的 `com.miui.mishare.connectivity`（MIShare）与 `NQNfcNci`（NFC）APK 里都完整编译了 tapshare / mitouch 代码，功能代码都在。
2. **不是小米互传版本问题**：5.4.1 与 5.5.2 都含相同入口逻辑。
3. **真正的门控**是一个 system 属性 **`nfc_mitouch_version`**：
   - `houji` 通过 `/product/etc/cust_features/device_features.xml` 里的
     `<float name="nfc_mitouch_version">1</float>` 把它置为 `1`；
   - `alioth` 的 `device_features` 里没有该项 → 属性为空 → MIShare 判定"不支持贴贴分享" → 入口隐藏。
4. 实测：仅 `resetprop nfc_mitouch_version 1` + 重启 NFC / MIShare 服务，入口即完整出现，开关可正常打开。`nfc.mitouch.share.enable`、`nfc.mitouch.target.type` 等非必需。

本模块因此在开机早期（`post-fs-data`）用 Magisk `resetprop` 注入 `nfc_mitouch_version=1`，并在 `service.sh` 中兜底重申；首次安装后自动把开关置为开启（之后尊重用户手动设置）。

**不修改 `/system` / `/vendor` / `/product` 任何文件**（这些分区在 alioth 上是 erofs 只读，也无法 remount），只操作运行时属性表与 `settings`，卸载并重启即可完全还原。

---

## 功能

- ✅ 恢复「设备互联 → 小米互传 → 贴贴分享」入口及二级设置页
- ✅ 首次安装自动开启贴贴分享开关，之后不再覆盖用户选择
- ✅ 支持在 Magisk / KernelSU / APatch 管理器内**自动检测 GitHub 更新**
- ✅ 仅运行时属性，不改系统分区，卸载干净

---

## 安装

1. 在 Magisk / KernelSU / APatch 管理器中安装本模块的 zip（`mishare-nfc-touch.zip`）。
2. 重启设备。
3. 打开 **设置 → 更多连接 → 设备互联 → 小米互传**，确认出现「贴贴分享」。

> 前置条件：设备已 root 并安装 Magisk（提供 `resetprop`）。已验证环境：Magisk `0972f67d-alpha`。
> 适用机型：以 Redmi K40 / `alioth` 为代表、缺 `nfc_mitouch_version` 的 HyperOS 机型。
> 其它机型如已有该入口，无需安装。

## 开关行为

- 首次安装：`service.sh` 在开机完成后执行 `settings put system mishare_near_share 1`，并写入标记 `.mishare_touch_initialized`。
- 之后用户可在设置里自由开关，模块不会再次覆盖。
- 想重置为"首次安装"行为：删除模块目录里的 `.mishare_touch_initialized` 后重启。

## 卸载

在管理器中禁用/移除模块并重启。`uninstall.sh` 会删除 `nfc_mitouch_version` 属性与 `mishare_near_share` 设置，恢复原状。

## 故障排查

- **入口仍不出现**：确认模块已启用且 `post-fs-data.sh` 执行成功：
  ```sh
  adb shell getprop nfc_mitouch_version   # 应为 1
  ```
  若为空，手动测试：`adb shell 'su -c "resetprop nfc_mitouch_version 1; am force-stop com.android.nfc; am force-stop com.miui.mishare.connectivity"'` 后重开设置页。
- **开关是关的**：进入「贴贴分享」二级页手动打开；或删除 `.mishare_touch_initialized` 重启让它重新置 1。
- **更新检测不到**：确认 `module.prop` 里的 `updateJson` URL 可访问，且仓库 `update.json` 存在。

---

## 自动更新机制

模块 `module.prop` 含：

```
updateJson=https://raw.githubusercontent.com/Arilt/mishare-nfc-touch/main/update.json
```

管理器会拉取该 JSON 并与本地 `versionCode` 比较，发现新版本即提示下载安装。`update.json` 由 CI 在每次发版时自动刷新（`zipUrl` 指向 `releases/latest/download/mishare-nfc-touch.zip`，稳定文件名）。

---

## 构建

### 本地

```sh
python3 scripts/build_module.py          # 读 VERSION，输出到 build/
python3 scripts/build_module.py --version 1.0.1 --out build
```

单次来源为 `VERSION`；`versionCode` 自动按 `major*10000 + minor*100 + patch` 计算。

### GitHub Actions

`.github/workflows/build-release.yml`：

- 触发：push `v*` tag，或 `workflow_dispatch`
- 流程：构建 zip → 上传 artifact → 附到 Release → 刷新 `update.json` 并推回 `main`
- 产物：`mishare-nfc-touch.zip`（稳定名）、`mishare-nfc-touch-vX.Y.Z.zip`、`SHA256SUMS`

**发版步骤**：更新 `VERSION` 与 `CHANGELOG.md` → commit/push → `git tag vX.Y.Z && git push origin vX.Y.Z`。CI 自动完成其余工作。

---

## 目录结构

```
mishare-nfc-touch/
├── magisk/mishare-nfc-touch/   # 模块源码（刷入内容）
│   ├── module.prop
│   ├── post-fs-data.sh          # 开机早期注入属性
│   ├── service.sh               # 兜底重申 + 首次开启开关
│   ├── customize.sh             # 安装提示/权限
│   └── uninstall.sh             # 卸载还原
├── scripts/build_module.py      # 构建 zip
├── .github/workflows/           # 自动构建 + 发版 + 更新元数据
├── VERSION                      # 版本唯一来源
├── update.json                  # 更新元数据（CI 自动刷新）
├── CHANGELOG.md
└── README.md
```

## 许可证

见 [LICENSE](LICENSE)。
