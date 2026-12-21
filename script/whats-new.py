#!/usr/bin/env python3
"""Writes ASMO/Resources/WhatsNew.json from the "### Highlights" / 「### 亮点」 part of each release in
CHANGELOG.md and CHANGELOG.zh.md: the lines the app shows once after an update (see ASMO/Domain/WhatsNew.swift).
Run by script/release.sh; Tests/WhatsNewTests.swift fails if the file falls behind the changelogs."""
import json, pathlib, re

root = pathlib.Path(__file__).resolve().parent.parent


def parts(v):
    return [int(p) if p.isdigit() else 0 for p in v.strip("vV ").split(".")]


def key(v):
    p = parts(v)
    return p + [0] * (6 - len(p))


def highlights(text):
    out, version, inside = {}, None, False
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("## "):
            version = line[3:].split("·")[0].strip()
            inside = False
        elif line.startswith("### "):
            inside = line[4:].strip().lower() in ("highlights", "亮点")
        elif inside and version and line.startswith("- "):
            out.setdefault(version, []).append(line[2:].strip())
    return out


en = highlights((root / "CHANGELOG.md").read_text())
zh = highlights((root / "CHANGELOG.zh.md").read_text())
versions = {}
for v in list(en) + list(zh):
    versions.setdefault(tuple(key(v)), v)
entries = [{"version": versions[k], "en": en.get(versions[k], []), "zh": zh.get(versions[k], [])}
           for k in sorted(versions, reverse=True)]
out = root / "ASMO/Resources/WhatsNew.json"
out.write_text(json.dumps(entries, ensure_ascii=False, indent=2) + "\n")
print(f"{out.relative_to(root)}: {len(entries)} releases")
