#!/usr/bin/env python3
"""Build the flashable Magisk module zip for mishare-nfc-touch.

Reads VERSION (single source of truth), stamps version/versionCode into a
temporary copy of module.prop, then zips the module directory. Executable bits
of *.sh are preserved via ZIP external attributes. Also emits SHA256SUMS.

Usage:
    python3 scripts/build_module.py [--out build] [--version 1.0.0]
"""
from __future__ import annotations

import argparse
import hashlib
import re
import shutil
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "magisk" / "mishare-nfc-touch"


def version_code(version: str) -> int:
    parts = [int(x) for x in re.findall(r"\d+", version)[:3]]
    while len(parts) < 3:
        parts.append(0)
    return parts[0] * 10000 + parts[1] * 100 + parts[2]


def build(version: str, out: Path) -> Path:
    if not SRC.is_dir():
        raise SystemExit(f"module source not found: {SRC}")
    code = version_code(version)
    out.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory() as td:
        staged = Path(td) / "mishare-nfc-touch"
        shutil.copytree(SRC, staged)

        # Stamp version into module.prop
        prop = staged / "module.prop"
        text = prop.read_text(encoding="utf-8")
        text = re.sub(r"(?m)^version=.*$", f"version=v{version}", text)
        text = re.sub(r"(?m)^versionCode=.*$", f"versionCode={code}", text)
        prop.write_text(text, encoding="utf-8")

        vzip = out / f"mishare-nfc-touch-v{version}.zip"
        stable = out / "mishare-nfc-touch.zip"

        import zipfile
        # Magisk's own unzip requires Unix-mode ZIP entries (create_system=3);
        # Windows zipfile.write() marks entries as DOS (create_system=0), which
        # causes scripts to be skipped. Build ZipInfo explicitly with Unix attrs.
        for target in (vzip, stable):
            with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as zf:
                for f in sorted(staged.rglob("*")):
                    if not f.is_file():
                        continue
                    arc = f.relative_to(staged).as_posix()
                    zi = zipfile.ZipInfo(arc)
                    zi.create_system = 3  # Unix — required by Magisk unzip
                    zi.external_attr = (0o100755 if f.suffix == ".sh" else 0o100644) << 16
                    zi.compress_type = zipfile.ZIP_DEFLATED
                    zf.writestr(zi, f.read_bytes())

    # SHA256SUMS for both artifacts
    lines = []
    for target in (vzip, stable):
        h = hashlib.sha256(target.read_bytes()).hexdigest()
        lines.append(f"{h}  {target.name}")
    (out / "SHA256SUMS").write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"built: {vzip}")
    print(f"built: {stable}")
    print(f"sha256: {(out / 'SHA256SUMS').read_text(encoding='utf-8').strip()}")
    return vzip


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(ROOT / "build"))
    ap.add_argument("--version", default=None)
    args = ap.parse_args()
    version = args.version or (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    build(version, Path(args.out))


if __name__ == "__main__":
    main()
