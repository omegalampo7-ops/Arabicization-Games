#!/usr/bin/env python3
"""Rewrite pixels of uncompressed (RGBA32) Texture2D objects inside a real Unity APK.

The rewrite is deliberately size preserving: an RGBA32 texture keeps the same
m_CompleteImageSize, so the serialized file keeps its exact byte length and the
APK entry can be replaced without touching the split header or the file table.

Usage:
  unity-texture-patch.py --apk-in A.apk --apk-out B.apk --report report.json \
      --texture gear-button --texture hud-chip
"""
from __future__ import annotations

import argparse
import json
import sys
import zipfile

import UnityPy
from PIL import Image, ImageDraw

RGBA32 = 4
# Android's own signature files are dropped so the rebuilt APK can be re-signed.
SIG_PREFIXES = ("META-INF/",)
SIG_SUFFIXES = (".RSA", ".SF", ".MF", ".DSA", ".EC")


def paint(original: Image.Image) -> Image.Image:
    """Magenta fill, black frame and a white cross: unmistakable on screen."""
    width, height = original.size
    marked = Image.new("RGBA", (width, height), (255, 0, 255, 255))
    draw = ImageDraw.Draw(marked)
    draw.rectangle([4, 4, width - 5, height - 5], outline=(0, 0, 0, 255), width=6)
    draw.line([width // 2, 20, width // 2, height - 20], fill=(255, 255, 255, 255), width=10)
    draw.line([20, height // 2, width - 20, height // 2], fill=(255, 255, 255, 255), width=10)
    return marked


def patch_entry(payload: bytes, wanted: set[str], patched: list[dict]) -> bytes | None:
    """Return new payload bytes when at least one wanted texture was rewritten."""
    try:
        environment = UnityPy.load(payload)
    except Exception:
        return None
    touched = False
    for obj in environment.objects:
        if obj.type.name != "Texture2D":
            continue
        data = obj.read()
        name = str(getattr(data, "m_Name", "") or "")
        if name not in wanted:
            continue
        if int(getattr(data, "m_TextureFormat", -1)) != RGBA32:
            continue
        image = data.image
        if image is None:
            continue
        before = image.convert("RGBA")
        after = paint(before)
        data.image = after
        data.save()
        touched = True
        patched.append({"texture": name, "width": before.size[0], "height": before.size[1]})
    if not touched:
        return None
    files = list(environment.files.values())
    if len(files) != 1:
        raise SystemExit(f"expected one serialized file per APK entry, got {len(files)}")
    rebuilt = files[0].save()
    if len(rebuilt) != len(payload):
        # UnityPy may re-serialise with a different trailing alignment. That is
        # safe for a single-entry serialized file, never for a split group whose
        # header carries the total size, so the caller checks group membership.
        patched[-1]["sizeBefore"] = len(payload)
        patched[-1]["sizeAfter"] = len(rebuilt)
    return rebuilt


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--apk-in", required=True)
    parser.add_argument("--apk-out", required=True)
    parser.add_argument("--report", required=True)
    parser.add_argument("--texture", action="append", required=True)
    args = parser.parse_args()

    wanted = set(args.texture)
    patched: list[dict] = []
    scanned = 0
    replaced = 0

    with zipfile.ZipFile(args.apk_in) as source, zipfile.ZipFile(args.apk_out, "w") as target:
        names = set(source.namelist())
        for info in source.infolist():
            if info.filename.startswith(SIG_PREFIXES) and info.filename.endswith(SIG_SUFFIXES):
                continue
            payload = source.read(info.filename)
            new_payload = None
            if info.filename.startswith("assets/bin/Data/"):
                scanned += 1
                new_payload = patch_entry(payload, wanted, patched)
                if new_payload is not None and any(
                    other.startswith(info.filename + ".split") for other in names
                ):
                    raise SystemExit(
                        f"{info.filename} belongs to a split group; refusing to change its size"
                    )
            entry = zipfile.ZipInfo(info.filename, date_time=info.date_time)
            entry.compress_type = info.compress_type
            entry.external_attr = info.external_attr
            target.writestr(entry, new_payload if new_payload is not None else payload)
            if new_payload is not None:
                replaced += 1

    report = {
        "apkIn": args.apk_in,
        "apkOut": args.apk_out,
        "entriesScanned": scanned,
        "entriesReplaced": replaced,
        "texturesPatched": len(patched),
        "textures": patched,
    }
    with open(args.report, "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)
    print(json.dumps({k: report[k] for k in ("entriesScanned", "entriesReplaced", "texturesPatched")}))
    if not patched:
        print("no requested RGBA32 texture found in the APK", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
