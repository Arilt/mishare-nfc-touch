# Changelog

本文件记录所有重要变更。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循语义化版本。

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

### 说明
- 根因经实测确认：入口显示的唯一门控是 system 属性 `nfc_mitouch_version`，与小米互传/NFC 版本无关；`nfc.mitouch.share.enable`、`nfc.mitouch.target.type` 非必需。
- 适用：Redmi K40 / `alioth`（`M2012K11AC`）等缺少该 feature 的 HyperOS 机型；已验证于 HyperOS 4.0 / Android 17、Magisk `0972f67d-alpha`。

## [未发布] - 构建修复

### 修复
- `build_module.py`：ZIP 条目显式使用 Unix 属性（`create_system=3`），避免 Windows 下 DOS 属性导致 Magisk 解压器跳过脚本。
- `customize.sh`：显式为 `post-fs-data.sh` / `service.sh` / `uninstall.sh` 设置 0755 可执行位。
- 已在 alioth 实测：刷入后重启，模块自动激活，`nfc_mitouch_version=1`、`mishare_near_share=1`。
