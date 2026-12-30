#!/usr/bin/env python3
"""生成 lib/core/emoji_data.dart（聊天表情短码 → Unicode emoji）。

数据来源（均为 MIT 许可、2026-12 仍在维护）：
  - thisnick/agent-wechat: packages/client-ui/src/emoji-aliases.json
    245 个方括号短码，含简繁中文 / 英文 / 旧版 `/::)` 表情。
  - finalpi/wechat2tg: crates/bridge-core/src/wechat_emoji.rs
    新版微信 HD 表情表（含 [發] [红包] [666] 等），用来补第一条缺的短码。

补充表：经典 QQ / TIM 表情里上述两个源都没有的少数几个，按通用含义映射。
重新生成：python3 tool/gen_emoji_map.py
"""

from __future__ import annotations

import json
import re
import urllib.request
from pathlib import Path

AGENT_WECHAT_URL = (
    "https://raw.githubusercontent.com/thisnick/agent-wechat/"
    "HEAD/packages/client-ui/src/emoji-aliases.json"
)
WECHAT2TG_URL = (
    "https://raw.githubusercontent.com/finalpi/wechat2tg/"
    "HEAD/crates/bridge-core/src/wechat_emoji.rs"
)

# 经典 QQ / TIM 表情表里，两个上游都没覆盖到的短码。
SUPPLEMENT = {
    "乱舞": "💃",
    "冷汗": "😰",
    "刀": "🗡️",
    "右太极": "☯️",
    "吓": "😱",
    "回头": "🙄",
    "左哼哼": "😤",
    "左太极": "☯️",
    "怄火": "😡",
    "投降": "🙌",
    "激动": "🤩",
    "爱你": "😘",
    "爱情": "💑",
    "献吻": "😘",
    "瓢虫": "🐞",
    "疯了": "😵",
    "糗大了": "😳",
    "茶": "🍵",
    "跳绳": "🤸",
    "酷": "😎",
    "飞吻": "😘",
    "饥饿": "😋",
}

OUT = Path(__file__).resolve().parent.parent / "lib/core/emoji_data.dart"


def fetch(url: str) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": "gzspace-emoji-gen"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read().decode("utf-8")


def parse_agent_wechat(raw: str) -> dict[str, str]:
    data = json.loads(raw)
    result = {}
    for code, emoji in data.items():
        if code.startswith("[") and code.endswith("]") and len(code) > 2:
            result[code[1:-1]] = emoji
    return result


def parse_wechat2tg(raw: str) -> dict[str, str]:
    result = {}
    # (&["[微笑]", "[Smile]"], "6145...", "🙂"),
    pattern = re.compile(r'\(&\[(.*?)\],\s*"[^"]*",\s*"(.*?)"\),')
    for line in raw.splitlines():
        match = pattern.search(line)
        if not match:
            continue
        emoji = match.group(2)
        for alias in re.findall(r'"([^"]*)"', match.group(1)):
            if alias.startswith("[") and alias.endswith("]") and len(alias) > 2:
                result.setdefault(alias[1:-1], emoji)
    return result


def dart_escape(text: str) -> str:
    return text.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$")


def generate(mapping: dict[str, str]) -> str:
    lines = [
        "// GENERATED FILE — 不要手改，重新生成：python3 tool/gen_emoji_map.py",
        "//",
        "// 聊天表情短码 → Unicode emoji。数据来源（MIT）：",
        "//   - https://github.com/thisnick/agent-wechat (emoji-aliases.json)",
        "//   - https://github.com/finalpi/wechat2tg (wechat_emoji.rs)",
        "// 少量两个源都没覆盖的经典 QQ/TIM 短码由生成脚本的补充表提供。",
        "library;",
        "",
        "const emojiByCode = <String, String>{",
    ]
    for code in sorted(mapping):
        lines.append(
            f"  '{dart_escape(code)}': '{dart_escape(mapping[code])}',"
        )
    lines.append("};")
    lines.append("")
    return "\n".join(lines)


def main() -> None:
    merged = parse_wechat2tg(fetch(WECHAT2TG_URL))
    merged.update(parse_agent_wechat(fetch(AGENT_WECHAT_URL)))
    for code, emoji in SUPPLEMENT.items():
        merged.setdefault(code, emoji)
    OUT.write_text(generate(merged), encoding="utf-8")
    print(f"wrote {OUT} ({len(merged)} codes)")


if __name__ == "__main__":
    main()
