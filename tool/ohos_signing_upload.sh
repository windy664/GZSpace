#!/usr/bin/env bash
# 在「已用 DevEco 自动签名」的机器上一条命令完成上传：
#   bash tool/ohos_signing_upload.sh /path/to/ohos [owner/repo]
# 依赖：gh（已登录有 repo 权限）
set -euo pipefail
ohos="${1:?用法: $0 <ohos 目录> [owner/repo]}"
repo="${2:-windy664/GZSpace}"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
bash "$(dirname "$0")/ohos_signing_pack.sh" "$ohos" > "$tmp"

gh secret set OHOS_SIGNING_TAR_B64 --repo "$repo" < "$tmp"
echo "已写入 Secret：$repo / OHOS_SIGNING_TAR_B64"
gh workflow run ohos.yml --repo "$repo" \
  -f 'flutter_ref=3.50.0+ohos-1.4.3' -f build_mode=debug
echo "已触发 OHOS workflow：https://github.com/$repo/actions/workflows/ohos.yml"
