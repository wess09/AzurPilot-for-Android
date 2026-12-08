#!/usr/bin/env python3
"""ARB 键追加工具(开发机一次性/批量维护用)。

从 stdin 读入 JSON:{key: {"zh": ..., "en": ..., "ja": ..., "tw": ...}},
合并进 src/ui/lib/l10n/ 下四份 ARB。zh 为模板源;占位符元数据请手工维护。
"""
import json
import sys
from pathlib import Path

L10N_DIR = Path(__file__).resolve().parents[2] / "src" / "ui" / "lib" / "l10n"
FILES = {"zh": "app_zh.arb", "en": "app_en.arb", "ja": "app_ja.arb", "tw": "app_zh_Hant.arb"}

entries = json.load(sys.stdin)
for lang, fname in FILES.items():
    p = L10N_DIR / fname
    arb = json.loads(p.read_text(encoding="utf-8"))
    for key, v in entries.items():
        if lang not in v:
            raise SystemExit(f"{key}: missing translation for {lang}")
        arb[key] = v[lang]
    p.write_text(json.dumps(arb, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{fname}: +{len(entries)}")
