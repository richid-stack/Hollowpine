#!/usr/bin/env python3
"""Reads the header strings of binary .fbx files to say where they came from and what skeleton they carry.

It does not parse animation curves (Blender does that later); it only looks for tell-tale names, so we can tell
whether a file is a Mixamo download, which rig it uses and whether it carries a mesh.
Standard library only.

    python3 -I tools/library/fbx_report.py <folder or .fbx>
"""
import re
import struct
import sys
from pathlib import Path

MAKERS = re.compile(rb"(Mixamo|Adobe|Rokoko|Cascadeur|MotionBuilder|Blender|Maya|3ds Max|Unity|Unreal)", re.I)


def describe(path):
    data = path.read_bytes()
    kind = "binary" if data.startswith(b"Kaydara FBX Binary") else "ascii/other"
    version = struct.unpack("<I", data[23:27])[0] if kind == "binary" and len(data) > 27 else 0
    mixamo = sorted(set(m.decode() for m in re.findall(rb"mixamorig\d*:(\w+)", data)))
    models = sorted(set(m.decode("latin1") for m in re.findall(rb"([A-Za-z0-9_:. -]{2,60})\x00\x01Model", data)))
    makers = sorted(set(m.decode("latin1").lower() for m in MAKERS.findall(data[:20000])))
    skinned = b"Deformer" in data and b"Geometry" in data
    rig = f"mixamorig {len(mixamo)} bones" if mixamo else f"{len(models)} nodes"
    sample = "" if mixamo else " e.g. " + ", ".join(models[:6])
    return (f"{path.name}  {len(data) / 1e6:.2f} MB  fbx{version // 1000}.{version % 1000 // 100}  {kind}  {rig}"
            f"  mesh={'yes' if skinned else 'no'}  hints={','.join(makers) or '-'}{sample}"), bool(mixamo)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    root = Path(sys.argv[1])
    files = [root] if root.is_file() else sorted(root.rglob("*.fbx"))
    lines, m = [], 0
    for f in files:
        try:
            line, is_mixamo = describe(f)
        except Exception as e:  # a damaged file must not stop the report
            line, is_mixamo = f"{f.name}: unreadable ({e})", False
        lines.append(line)
        m += is_mixamo
    print(f"{len(files)} fbx files, {m} with the Mixamo skeleton (mixamorig)")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
