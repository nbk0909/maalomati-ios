#!/usr/bin/env python3
"""Writes (or with --check verifies) Maalomati/Web/manifest.json: the pages' version and the sha256 of each file.

The app downloads the pages from GitHub only when this version is higher than the one it shows, and only keeps
a download whose files all match these hashes. Raise UI_VERSION with every change to the pages.
"""
import hashlib, json, os, sys

UI_VERSION = "1.0.1"
MIN_SHELL = 1  # WebUI.bridgeVersion the pages need
WEB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Maalomati", "Web")


def build():
    files = {}
    for name in sorted(os.listdir(WEB)):
        if name == "manifest.json" or name.startswith("."):
            continue
        with open(os.path.join(WEB, name), "rb") as fh:
            files[name] = hashlib.sha256(fh.read()).hexdigest()
    return {"ui": UI_VERSION, "minShell": MIN_SHELL, "files": files}


def main():
    want = build()
    path = os.path.join(WEB, "manifest.json")
    if "--check" in sys.argv:
        with open(path, encoding="utf-8") as fh:
            have = json.load(fh)
        if have != want:
            print("manifest.json is out of date: run python3 tools/web_manifest.py and commit", file=sys.stderr)
            sys.exit(1)
        print(f"pages {want['ui']}: {len(want['files'])} files match manifest.json")
        return
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(want, fh, ensure_ascii=False, indent=1, sort_keys=True)
        fh.write("\n")
    print(json.dumps(want, indent=1))


if __name__ == "__main__":
    main()
