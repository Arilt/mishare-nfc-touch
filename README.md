# MiShare NFC Touch Share Enabler

一个 Magisk 模块，为缺少 `ro.vendor.nfc.mitouch` 特性的 HyperOS 机型恢复「小米互传 → 贴贴分享」入口。

> 贴贴分享 = 两台设备背部 NFC 区域贴近即可快速分享照片/文件/WLAN 密码等，见
> [Xiaomi HyperConnect ab0018](https://hyperos.mi.com/continuity/abilities/ab0018)。
> 本模块不编译任何功能代码，只补上决定入口是否显示的 feature 属性。

> [!IMPORTANT]
> **免责声明**：本模块仅供你在**自己合法拥有、且已 root 的设备**上使用，用于恢复厂商在本机隐藏的功能入口。
> 它不是小米官方产品，与小米/Xiaomi/HyperOS 无任何隶属或背书关系；商标仅用于描述兼容性。
> 使用本模块可能导致保修失效，并存在因设备差异带来的不确定风险，请自行备份数据并谨慎使用。
> 本模块**不联网、不收集或上传任何数据、不绕过任何服务端鉴权**。作者不对任何直接或间接损失负责。
> 详见 [法律与合规说明](docs/legal.md) 与 [LICENSE](LICENSE)。

## 主要功能

- ✅ 恢复「设备互联 → 小米互传 → 贴贴分享」入口及二级设置页
- ✅ 恢复系统分享面板「碰一碰」卡片与贴贴提示窗，打通双向碰一碰互传（不再跳 404 网页）
- ✅ 首次安装自动开启贴贴分享开关，之后不再覆盖用户选择
- ✅ 支持在 Magisk / KernelSU / APatch 管理器内自动检测 GitHub 更新
- ✅ 仅运行时属性 + sepolicy + 开机 overlay，不改任何系统分区真实文件，卸载干净；不内置、不替换任何厂商 APK

## 使用方法

1. 在 Magisk / KernelSU / APatch 管理器中安装 `mishare-nfc-touch.zip`。
2. 重启设备。
3. 打开 **设置 → 更多连接 → 设备互联 → 小米互传**，确认出现「贴贴分享」。

> 前置条件：设备已 root 并安装 Magisk（提供 `resetprop`）。已验证环境：Magisk `0972f67d-alpha`、HyperOS 4.0 / Android 17（Redmi K40 / `alioth`）。已有该入口的机型无需安装。

## 文件目录

```text
mishare-nfc-touch/
├── magisk/mishare-nfc-touch/   # 模块源码（刷入内容）
│   ├── module.prop
│   ├── post-fs-data.sh          # 开机早期：门控属性 + sepolicy + cust 特性 overlay
│   ├── cust_features/           # device_features.xml（mishare_support_tapshare=true）
│   ├── sepolicy.rule            # 放行 nfc 域读取 vendor_default_prop
│   ├── service.sh               # 兜底重申 + 首次开启开关
│   ├── customize.sh             # 安装提示/权限
│   └── uninstall.sh             # 卸载还原
├── scripts/build_module.py      # 构建 zip
├── .github/workflows/           # 自动构建 + 发版 + 更新元数据
├── docs/                        # 分类文档（见下）
├── VERSION                      # 版本唯一来源
├── update.json                  # 更新元数据（CI 自动刷新）
├── CHANGELOG.md
├── LICENSE
└── README.md
```

## 更多文档

- [工作原理与诊断过程](docs/principle.md) — 为什么入口缺失、门控属性如何确定、判定日志
- [使用说明](docs/usage.md) — 安装、开关行为、卸载、故障排查
- [自动更新机制](docs/updates.md) — update.json 与管理器更新检测
- [构建与发版](docs/build.md) — 本地构建、GitHub Actions、发版流程
- [法律与合规说明](docs/legal.md) — 使用边界、合规判定、商标与许可证

## 发布

仓库首次关联远端并推送（GitHub 上先创建空仓库 `mishare-nfc-touch`，不要初始化 README）：

```sh
git remote add origin https://github.com/Arilt/mishare-nfc-touch.git
git branch -M main
git push -u origin main
```

后续发版（改好 `VERSION` 与 `CHANGELOG.md` 并提交后）：

```sh
git tag v1.1.0
git push origin v1.1.0
```

推送 tag 后 GitHub Actions 自动构建 zip、创建 Release 并刷新 `update.json`；完整流程见[构建与发版](docs/build.md)。

## 许可证

见 [LICENSE](LICENSE)。
