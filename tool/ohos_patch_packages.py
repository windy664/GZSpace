#!/usr/bin/env python3
"""给还不认识 TargetPlatform.ohos 的第三方包补一个 case（CI 用）。"""
import glob, pathlib

patched = 0
for t in glob.glob(str(pathlib.Path.home() / '.pub-cache/hosted/*/gpt_markdown-*/lib/shared_render.dart')):
    p = pathlib.Path(t)
    s = p.read_text()
    old = 'case TargetPlatform.android:\n      case TargetPlatform.iOS:\n      case TargetPlatform.fuchsia:'
    new = 'case TargetPlatform.android:\n      case TargetPlatform.iOS:\n      case TargetPlatform.ohos:\n      case TargetPlatform.fuchsia:'
    if old in s and 'TargetPlatform.ohos' not in s:
        p.write_text(s.replace(old, new, 1))
        patched += 1
        print('patched', p)
print('patched files:', patched)
