"""Downloads the third-party assets listed in sources.json and checks them.

    python3 -I tools/assets/fetch.py <out dir>            download and verify everything listed
    python3 -I tools/assets/fetch.py <out dir> --models-only   only the 3D models (quick)
    python3 -I tools/assets/fetch.py <out dir> --browse   also list candidates and make contact sheets

Meant to run on GitHub's machines; some of these sites cannot be reached from every workspace.
"""
import hashlib, json, os, shutil, subprocess, sys, time, urllib.request, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
UA = "Hollowpine-asset-fetch/1.0 (+https://github.com/richid-stack/Hollowpine)"
API = "https://api.polyhaven.com"
TEXTURE_MAPS = {"Diffuse": "albedo", "nor_gl": "normal", "Rough": "rough"}


def open_url(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=120)


def download(url, path, tries=4):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for attempt in range(1, tries + 1):
        try:
            with open_url(url) as r, open(path + ".part", "wb") as f:
                shutil.copyfileobj(r, f, 1 << 20)
            os.replace(path + ".part", path)
            return path
        except Exception as e:
            if attempt == tries:
                raise
            print(f"  retry {attempt} after: {e}", flush=True)
            time.sleep(5 * attempt)


def get_json(url):
    with open_url(url) as r:
        return json.load(r)


def digest(path, kind):
    h = hashlib.new(kind)
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def done(marker, stamp):
    return os.path.isfile(marker) and open(marker).read() == stamp


def fetch_pack(p, out):
    dest = os.path.join(out, p["name"])
    marker, stamp = os.path.join(dest, ".ok"), p["url"] + " " + p["sha256"]
    if done(marker, stamp):
        print("have", p["name"])
        return dest
    zpath = download(p["url"], os.path.join(out, "_downloads", p["name"] + ".zip"))
    size, sha = os.path.getsize(zpath), digest(zpath, "sha256")
    print(f"got {p['name']}: {size} bytes, sha256 {sha}")
    if p["sha256"] and sha != p["sha256"]:
        sys.exit(f"CHECKSUM MISMATCH for {p['name']}: expected {p['sha256']}")
    if not p["sha256"] and size != p["bytes"]:
        sys.exit(f"SIZE MISMATCH for {p['name']}: expected {p['bytes']}")
    shutil.rmtree(dest, ignore_errors=True)
    with zipfile.ZipFile(zpath) as z:
        z.extractall(dest)  # zipfile strips absolute paths and ".." parts
    os.remove(zpath)
    open(marker, "w").write(stamp)
    return dest


def checked_file(info, path):
    if not (os.path.isfile(path) and digest(path, "md5") == info["md5"]):
        download(info["url"], path)
        if digest(path, "md5") != info["md5"]:
            sys.exit(f"CHECKSUM MISMATCH for {info['url']}")


def fetch_texture(t, out):
    files = get_json(f"{API}/files/{t['id']}")
    dest = os.path.join(out, "textures", t["name"])
    for key, short in TEXTURE_MAPS.items():
        checked_file(files[key][t["res"]]["jpg"], os.path.join(dest, short + ".jpg"))
    # The real-world size of one tile, so the game can show the surface at true scale.
    millimetres = get_json(f"{API}/info/{t['id']}").get("dimensions") or []
    size = [round(v / 1000.0, 3) for v in millimetres[:2]]
    with open(os.path.join(dest, "info.json"), "w") as f:
        json.dump({"id": t["id"], "size_m": size}, f)
    print("have texture", t["name"], "=", t["id"], "tile", size, "m")


def fetch_model(m, out):
    """One Poly Haven model as glTF: the .gltf, its .bin and its texture files, kept at the paths the .gltf expects."""
    files = get_json(f"{API}/files/{m['id']}")
    entry = files["gltf"][m["res"]]["gltf"]
    dest = os.path.join(out, "models", m["name"])
    name = os.path.basename(entry["url"].split("?")[0])
    checked_file(entry, os.path.join(dest, name))
    for rel, info in (entry.get("include") or {}).items():
        checked_file(info, os.path.join(dest, rel))
    with open(os.path.join(dest, "model.json"), "w") as f:
        json.dump({"id": m["id"], "gltf": name}, f)
    print("have model", m["name"], "=", m["id"], m["res"], name, len(entry.get("include") or {}), "files")


def fetch_sky(s, out):
    files = get_json(f"{API}/files/{s['id']}")
    checked_file(files["hdri"][s["res"]]["hdr"], os.path.join(out, "skies", s["name"] + ".hdr"))
    print("have sky", s["name"], "=", s["id"])


def sheet(images, path, tile=6):
    """images: list of (label, file). Writes a labelled grid with ImageMagick."""
    if not images:
        return
    cmd = ["montage", "-background", "#222222", "-fill", "white", "-pointsize", "13"]
    for label, f in images:
        cmd += ["-label", label, f]
    cmd += ["-tile", f"{tile}x", "-geometry", "200x200+6+6", path]
    subprocess.run(cmd, check=True)
    print("sheet", path, len(images))


def browse_pack(root, sheets):
    by_kind = {}
    for folder, _, names in os.walk(root):
        for n in sorted(names):
            rel = os.path.relpath(os.path.join(folder, n), root)
            if n.endswith((".mhclo", ".mhmat", ".proxy", ".mhskel", ".json")):
                print("FILE", rel)
            if n.endswith(".thumb"):
                kind = rel.split(os.sep)[0]
                png = os.path.join(sheets, "_t", rel.replace(os.sep, "_") + ".png")
                os.makedirs(os.path.dirname(png), exist_ok=True)
                shutil.copy(os.path.join(folder, n), png)
                by_kind.setdefault(kind, []).append((os.path.splitext(n)[0][:28], png))
    for kind, images in sorted(by_kind.items()):
        sheet(sorted(images), os.path.join(sheets, f"mh_{kind}.jpg"))


def browse_polyhaven(sheets):
    textures = get_json(f"{API}/assets?t=textures")
    for word in ["asphalt", "concrete", "brick", "corrugated", "rust", "plaster", "wood", "mud"]:
        found = sorted((k for k, v in textures.items()
                        if word in k or word in " ".join(v.get("tags", []))),
                       key=lambda k: -textures[k].get("download_count", 0))[:12]
        images = []
        for k in found:
            print("TEXTURE", word, k, textures[k].get("download_count"))
            try:
                info = get_json(f"{API}/files/{k}")["Diffuse"]["1k"]["jpg"]
                images.append((k[:28], download(info["url"], os.path.join(sheets, "_t", k + ".jpg"))))
            except Exception as e:
                print("  skipped", k, e)
        sheet(images, os.path.join(sheets, f"tex_{word}.jpg"))
    skies = get_json(f"{API}/assets?t=hdris")
    for word in ["urban", "night", "overcast", "sunrise-sunset"]:
        found = sorted((k for k, v in skies.items() if word in v.get("categories", [])),
                       key=lambda k: -skies[k].get("download_count", 0))[:18]
        images = []
        for k in found:
            print("SKY", word, k, skies[k].get("download_count"), skies[k].get("categories"))
            url = skies[k].get("thumbnail_url") or f"https://cdn.polyhaven.com/asset_img/thumbs/{k}.png?width=256&height=256"
            try:
                images.append((k[:28], download(url, os.path.join(sheets, "_t", "sky_" + k + ".png"), tries=2)))
            except Exception as e:
                print("  skipped", k, e)
        sheet(images, os.path.join(sheets, f"sky_{word}.jpg"))


MODEL_WORDS = ["industrial", "urban", "street", "construction", "container", "barrel", "drum", "tyre", "tire", "pallet",
               "crate", "fence", "pole", "lamp", "light", "pipe", "cable", "bin", "trash", "dumpster", "cone", "barrier",
               "concrete", "brick", "metal", "rust", "wood", "plank", "cinder", "sack", "bag", "tool", "ladder", "scaffold",
               "shutter", "door", "window", "sign", "vent", "wire", "hydrant", "bollard", "chain", "gate", "shelf", "tank"]


def browse_models(sheets):
    """Writes models.txt (every Poly Haven model: id, name, categories, size, triangles) and contact sheets of the
    ones that could suit an industrial yard or a street. Only reads; nothing here goes into the game."""
    models = get_json(f"{API}/assets?t=models")
    print("MODELS in Poly Haven:", len(models))
    rows, picks = [], []
    for k, v in sorted(models.items(), key=lambda kv: -kv[1].get("download_count", 0)):
        words = " ".join([k, v.get("name", "")] + v.get("categories", []) + v.get("tags", [])).lower()
        keep = any(w in words for w in MODEL_WORDS)
        info = {}
        if keep:
            try:
                info = get_json(f"{API}/info/{k}")
            except Exception as e:
                print("  no info for", k, e)
        dims = info.get("dimensions") or []
        size = "x".join(f"{d / 1000.0:.2f}" for d in dims[:3]) if dims else "?"
        rows.append(f"{k} | {v.get('name')} | {','.join(v.get('categories', []))} | {','.join(v.get('tags', []))} "
                    f"| size_m {size} | tris {info.get('polycount', '?')} | downloads {v.get('download_count')} "
                    f"| authors {','.join((v.get('authors') or {}).keys())} | maxres {v.get('max_resolution')}")
        if keep:
            picks.append((k, v))
    with open(os.path.join(sheets, "models.txt"), "w") as f:
        f.write("\n".join(rows) + "\n")
    for n in range(0, len(picks), 36):
        images = []
        for k, v in picks[n:n + 36]:
            url = v.get("thumbnail_url") or f"https://cdn.polyhaven.com/asset_img/thumbs/{k}.png?width=256&height=256"
            try:
                images.append((k[:28], download(url, os.path.join(sheets, "_t", "model_" + k + ".png"), tries=2)))
            except Exception as e:
                print("  skipped", k, e)
        sheet(images, os.path.join(sheets, f"models_{n // 36 + 1:02d}.jpg"), tile=6)


def main():
    out = os.path.abspath(sys.argv[1])
    sources = json.load(open(os.path.join(HERE, "sources.json")))
    if "--models-only" in sys.argv:
        for m in sources.get("models", []):
            fetch_model(m, out)
        print("ASSETS OK (models only)")
        return
    packs = [fetch_pack(p, out) for p in sources["packs"]]
    for t in sources["textures"]:
        fetch_texture(t, out)
    for s in sources["skies"]:
        fetch_sky(s, out)
    for m in sources.get("models", []):
        fetch_model(m, out)
    if "--browse" in sys.argv:
        sheets = os.path.join(out, "_sheets")
        shutil.rmtree(sheets, ignore_errors=True)
        os.makedirs(sheets)
        for root in packs:
            browse_pack(root, sheets)
        browse_polyhaven(sheets)
        browse_models(sheets)
        shutil.rmtree(os.path.join(sheets, "_t"), ignore_errors=True)
    print("ASSETS OK")


if __name__ == "__main__":
    main()
