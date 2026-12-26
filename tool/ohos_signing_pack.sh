#!/usr/bin/env bash
# 在「已经用 DevEco 自动签名过」的机器上运行，生成一个可放进 GitHub Secret 的签名包。
#
#   bash tool/ohos_signing_pack.sh ~/Projects/GZSpace/ohos
#
# 输出：base64（整段复制，存到仓库 Secret：OHOS_SIGNING_TAR_B64）
set -euo pipefail

ohos="${1:?用法: $0 <ohos 目录>}"
profile="$ohos/build-profile.json5"
[[ -f "$profile" ]] || {
  echo "找不到 $profile：请先在 DevEco 里对 ohos/ 勾选 Automatically generate signature" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp "$profile" "$tmp/"

found=0
while IFS= read -r raw; do
  p="${raw%\"}"; p="${p#\"}"
  p="${p#file://}"
  case "$p" in
    "~/"*) p="$HOME/${p#\~/}" ;;
  esac
  [[ -f "$p" ]] || p="$ohos/$p"
  if [[ -f "$p" ]]; then
    cp "$p" "$tmp/"
    found=$((found + 1))
  else
    echo "警告：找不到签名文件 $raw" >&2
  fi
done < <(grep -oE '"[^"]+\.(p12|cer|p7b)"' "$profile" | sort -u)

if [[ "$found" -eq 0 ]]; then
  echo "没有在 build-profile.json5 里找到 .p12/.cer/.p7b，请确认已在 DevEco 配置签名" >&2
  exit 1
fi

tar czf "$tmp/signing.tgz" -C "$tmp" .
echo
echo "---- 复制下面整段，存为 GitHub Secret：OHOS_SIGNING_TAR_B64 ----" >&2
base64 -w0 "$tmp/signing.tgz"
echo
