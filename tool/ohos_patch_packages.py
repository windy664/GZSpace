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
# flex_color_scheme 9.0.0 的 switch 还不认识 TargetPlatform.ohos。
for t in glob.glob(str(pathlib.Path.home() / '.pub-cache/hosted/*/flex_color_scheme-*/lib/src/flex_adaptive.dart')):
    p = pathlib.Path(t); s = p.read_text(); before = s
    s = s.replace("""        case TargetPlatform.windows:
          return windowsWeb;
      }""","""        case TargetPlatform.windows:
          return windowsWeb;
        case TargetPlatform.ohos:
          return androidWeb;
      }""")
    s = s.replace("""        case TargetPlatform.windows:
          return windows;
      }""","""        case TargetPlatform.windows:
          return windows;
        case TargetPlatform.ohos:
          return android;
      }""")
    if s != before:
        p.write_text(s); patched += 1; print('patched', p)

for t in glob.glob(str(pathlib.Path.home() / '.pub-cache/hosted/*/flex_color_scheme-*/lib/src/flex_color_scheme.dart')):
    p = pathlib.Path(t); s = p.read_text(); before = s
    s = s.replace("""      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.fuchsia:
        break;""","""      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.fuchsia:
      case TargetPlatform.ohos:
        break;""")
    s = s.replace("""        case TargetPlatform.iOS:
        case TargetPlatform.fuchsia:
        case TargetPlatform.android:
          return 14;""","""        case TargetPlatform.iOS:
        case TargetPlatform.fuchsia:
        case TargetPlatform.android:
        case TargetPlatform.ohos:
          return 14;""")
    if s != before:
        p.write_text(s); patched += 1; print('patched', p)

print('patched files:', patched)
