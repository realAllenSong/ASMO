#!/usr/bin/env python3
"""Writes package-lock.json beside this file: the JavaScript libraries inside the app, with the versions their files state.

They are copied in by hand (ASMO/Resources), so no package manager knows them. The lock lets `rosetta ship deps`, GitHub
and `npm audit` say when one has a known hole. Run it after replacing a file; `--check` fails when it is behind.
"""
import json, pathlib, re, sys

here = pathlib.Path(__file__).resolve().parent
inside = here.parent.parent / "ASMO/Resources"
FOUND = {   # package: (file, where the file states the version)
    "mermaid": ("mermaid.min.js", r'\{(?:version:|\w+=)"(\d+\.\d+\.\d+)"\}'),
    "dompurify": ("mermaid.min.js", r'"DOMPurify"\);if\(\w+\.version="([\d.]+)"'),
    "katex": ("katex.min.js", r'version:"([\d.]+)"'),
    "@excalidraw/excalidraw": ("Excalidraw.bundle/excalidraw.production.min.js", r'VITE_PKG_VERSION:"([\d.]+)"'),
    "react": ("Excalidraw.bundle/react.production.min.js", r'\.version="([\d.]+)"'),
    "react-dom": ("Excalidraw.bundle/react-dom.production.min.js", r'version:"([\d.]+)'),
}

versions = {}
for package, (file, stated) in FOUND.items():
    found = set(re.findall(stated, (inside / file).read_text(errors="replace")))
    if len(found) != 1: sys.exit(f"{package}: {file} states {sorted(found) or 'no version'}; fix the pattern in {__file__}")
    versions[package] = found.pop()
direct = {p: v for p, v in versions.items() if p != "dompurify"}     # DOMPurify comes inside mermaid
lock = json.dumps({"name": "asmo-bundled", "lockfileVersion": 3, "requires": True, "packages": {
    "": {"name": "asmo-bundled", "dependencies": direct},
    **{f"node_modules/{p}": {"version": v} for p, v in sorted(versions.items())}}}, indent=2) + "\n"
file = here / "package-lock.json"
if "--check" in sys.argv:
    if not file.exists() or file.read_text() != lock: sys.exit("script/bundled/package-lock.json is behind the files: run script/bundled/lock.py")
else:
    file.write_text(lock)
print(", ".join(f"{p} {v}" for p, v in versions.items()))
