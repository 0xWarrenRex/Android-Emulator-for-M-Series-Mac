#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
commit=$(git rev-parse HEAD)
base="https://raw.githubusercontent.com/0xWarrenRex/Android-Emulator-for-M-Series-Mac/$commit/docs/images"
for name in client tablet phone updates privacy storage offline transfer; do
    path="docs/images/$name.png"
    git cat-file -e "$commit:$path" || { echo "Missing committed screenshot $path" >&2; exit 1; }
    git show "$commit:README.md" | grep -F "$path" >/dev/null || { echo "Missing README preview $path" >&2;exit 1; }
    [[ "$(sips -g format "$path" | awk '/format:/{print $2}')" == png ]]
done
cat RELEASE.md
cat <<MARKDOWN

> [使用许可 · License](https://github.com/0xWarrenRex/Android-Emulator-for-M-Series-Mac/blob/$commit/LICENSE) · 仅供个人学习使用，禁止商用、二次开发及再分发。
> Personal learning only. No commercial use, derivative development or redistribution.

## 效果图 · Screenshots

![多窗口 · Multi-window]($base/client.png)

| 平板桌面 · Tablet | 手机桌面 · Phone |
| --- | --- |
| <img src="$base/tablet.png" width="600" alt="Android 15 平板桌面"> | <img src="$base/phone.png" width="190" alt="Android 15 手机桌面"> |

### 设备与性能 · Device and storage

![原设备扩容 · Device expansion]($base/storage.png)

![离线扩容示例 · Offline expansion preview]($base/offline.png)

![扩容下载进度示例 · Download progress preview]($base/transfer.png)

### 生物识别与隐私 · Biometrics and privacy

![生物识别设置 · Optional biometric controls]($base/privacy.png)

### 更新与代理 · Updates and proxies

![更新与代理 · Updates and proxies]($base/updates.png)
MARKDOWN
