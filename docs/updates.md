# 自动更新机制

模块 `module.prop` 含：

```text
updateJson=https://raw.githubusercontent.com/Arilt/mishare-nfc-touch/main/update.json
```

Magisk / KernelSU / APatch 管理器会拉取该 JSON，并与本地 `versionCode` 比较，发现新版本即提示下载安装。

`update.json` 格式：

```json
{
  "version": "v1.1.0",
  "versionCode": 10100,
  "zipUrl": "https://github.com/Arilt/mishare-nfc-touch/releases/latest/download/mishare-nfc-touch.zip",
  "changelog": "https://raw.githubusercontent.com/Arilt/mishare-nfc-touch/main/CHANGELOG.md"
}
```

要点：

- `zipUrl` 指向 `releases/latest/download/mishare-nfc-touch.zip`，是**固定文件名**，每次发版覆盖同一资产，因此无需手改 URL。
- `update.json` 由 CI 在每次发版时自动刷新并推回 `main`（见[构建与发版](build.md)）。
- `versionCode` 由构建脚本按 `major*10000 + minor*100 + patch` 计算，与 `VERSION` 保持单一来源。
