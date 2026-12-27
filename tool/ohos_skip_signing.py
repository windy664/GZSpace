#!/usr/bin/env python3
"""CI 用：让 flutter ohos 跳过 AGC 自动签名，先产出 unsigned HAP。"""
import os, pathlib, sys

p = pathlib.Path(os.environ['HOME']) / 'flutter-ohos/packages/flutter_tools/lib/src/ohos/signing/signing.dart'
s = p.read_text()
needle = 'Future<void> ensureOhosSignedInfo(OhosProject ohosProject, {String? flavor}) async {'
if needle not in s:
    sys.exit('signing.dart: ensureOhosSignedInfo not found')
if 'CI: unsigned build' not in s:
    s = s.replace(needle, needle + '\n  return; // CI: unsigned build, signing handled separately', 1)
    p.write_text(s)
print('patched', p)
