#!/usr/bin/env python3
"""Reads .glb files and prints what is inside: skeleton size, bone names, animation clips and their lengths.

Standard library only, so it runs on any CI machine. Used to look inside asset packs from the owner's library
before we build anything on them.

    python3 -I tools/library/glb_report.py <folder or .glb> [--clips] > report.txt
"""
import json
import struct
import sys
from pathlib import Path


def read_glb(path):
    with open(path, "rb") as f:
        head = f.read(12)
        if len(head) < 12 or head[:4] != b"glTF":
            return None
        length = struct.unpack("<I", head[8:12])[0]
        chunk = f.read(8)
        size, kind = struct.unpack("<II", chunk)
        if kind != 0x4E4F534A:  # "JSON"
            return None
        return json.loads(f.read(size)), length


def describe(path, list_clips):
    got = read_glb(path)
    if got is None:
        return [f"{path}: not a readable glb"]
    doc, length = got
    nodes = doc.get("nodes", [])
    skins = doc.get("skins", [])
    anims = doc.get("animations", [])
    accessors = doc.get("accessors", [])
    out = [f"{path}  ({length / 1e6:.1f} MB)  meshes={len(doc.get('meshes', []))} nodes={len(nodes)} "
           f"skins={len(skins)} clips={len(anims)} materials={len(doc.get('materials', []))} "
           f"images={len(doc.get('images', []))}"]
    for i, skin in enumerate(skins):
        names = [nodes[j].get("name", f"#{j}") for j in skin.get("joints", [])]
        out.append(f"  skin {i}: {len(names)} bones: " + ", ".join(names[:70]) + (" ..." if len(names) > 70 else ""))
    lengths = []
    for a in anims:
        longest = 0.0
        for s in a.get("samplers", []):
            acc = accessors[s["input"]] if s.get("input", -1) < len(accessors) else {}
            if acc.get("max"):
                longest = max(longest, float(acc["max"][0]))
        lengths.append((a.get("name", "?"), longest))
    if lengths:
        total = sum(t for _, t in lengths)
        out.append(f"  clips: {len(lengths)}, {total:.0f} s in all, "
                   f"shortest {min(t for _, t in lengths):.2f} s, longest {max(t for _, t in lengths):.2f} s")
        if list_clips:
            out.extend(f"    {n}  {t:.2f}s" for n, t in lengths)
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    list_clips = "--clips" in sys.argv
    if not args:
        sys.exit(__doc__)
    root = Path(args[0])
    files = [root] if root.is_file() else sorted(root.rglob("*.glb"))
    if not files:
        print("no .glb files found")
    for f in files:
        print("\n".join(describe(f, list_clips)))


if __name__ == "__main__":
    main()
