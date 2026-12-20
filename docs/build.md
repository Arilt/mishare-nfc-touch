# 构建与发版

## 本地构建

```sh
python3 scripts/build_module.py                    # 读 VERSION，输出到 build/
python3 scripts/build_module.py --version 1.1.1 --out build
```

- 版本唯一来源为 `VERSION`；`versionCode` 自动按 `major*10000 + minor*100 + patch` 计算。
- 脚本会 stamped `module.prop` 的版本字段，并生成 `SHA256SUMS`。
- ZIP 条目显式使用 Unix 属性（`create_system=3`）并为 `.sh` 设置可执行位——Windows 下 Python `zipfile` 默认生成 DOS 属性，会导致 Magisk 解压器跳过脚本。

## GitHub Actions

`.github/workflows/build-release.yml`：

- 触发：push `v*` tag，或 `workflow_dispatch`（手动）。
- 流程：构建 zip → 上传 artifact → 附到 Release → 刷新 `update.json` 并推回 `main`。
- 产物：`mishare-nfc-touch.zip`（稳定名）、`mishare-nfc-touch-vX.Y.Z.zip`、`SHA256SUMS`。

## 发版步骤

1. 更新 `VERSION` 与 `CHANGELOG.md`。
2. commit / push 到 `main`。
3. 打 tag 并推送：`git tag vX.Y.Z && git push origin vX.Y.Z`。
4. CI 自动完成构建、Release 与 `update.json` 刷新。

首次推送仓库与发版的完整命令见 [README 的"发布"章节](../README.md#发布)。
