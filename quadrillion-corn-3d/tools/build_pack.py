#!/usr/bin/env python3
"""The pack of a theme (#289): its music, sounds, pictures and icons in one file, which the game fetches when the theme is first asked for (src/theme/pack.gd).
  python3 quadrillion-corn-3d/tools/build_pack.py neon_corn            themes/neon_corn/pack/{music,sounds,pictures,icons,fonts}/* -> packs/neon_corn-<8 of its sha256>.pack,
                                                                       and says so in data/themes.json and in the profile's from_pack
  python3 quadrillion-corn-3d/tools/build_pack.py --check              every pack is what its folder makes, and the catalogue says so
  python3 quadrillion-corn-3d/tools/build_pack.py --from DIR --id rough --version 0.1.0 --out FILE      a pack for a test, and nothing else is touched
  python3 quadrillion-corn-3d/tools/build_pack.py --icons              data/icon_lines.json from assets/icons/*.svg: an export keeps only the finished pictures of them,
                                                                       and a theme that has other colours draws them anew from their lines (src/theme/dress.gd)
The same folder gives the same file: no time and no name of a machine is in it. A thing that no slot is for (data/theme_slots.json), a sound louder than the
game's own (half of full scale) or not of 16 bits, a pack larger than BUDGET: refused.
"""
import argparse, array, glob, hashlib, io, json, os, re, struct, sys, wave, zlib
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
KINDS = {"music": ["ogg"], "sounds": ["wav"], "pictures": ["png", "webp"], "icons": ["svg", "png"], "fonts": ["ttf"]}
BUDGET = 5 * 1024 * 1024      # [draft] of one pack
PEAK = 0.5                    # sound.gd

def things(folder):
    slots = json.load(open(os.path.join(ROOT, "data", "theme_slots.json"), encoding="utf-8"))["files"]
    out = []
    for group in KINDS:
        for path in sorted(glob.glob(os.path.join(folder, group, "*"))):
            name, kind = os.path.splitext(os.path.basename(path))
            kind = kind[1:].lower()
            if kind not in KINDS[group]: sys.exit("%s/%s.%s: a pack has no such thing" % (group, name, kind))
            if name not in slots[group]: sys.exit("%s/%s: no slot is called that (data/theme_slots.json)" % (group, name))
            data = open(path, "rb").read()
            if kind == "wav":
                w = wave.open(io.BytesIO(data))
                if w.getsampwidth() != 2: sys.exit("%s: a sound has 16 bits" % path)
                a = array.array("h", w.readframes(w.getnframes()))
                if a and max(max(a), -min(a)) > PEAK * 32768 + 1: sys.exit("%s reaches %.3f of full scale: %.2f at the most" % (path, max(max(a), -min(a)) / 32768, PEAK))
            out.append((group + "/" + name, kind, data))
    return out

def pack(folder, id_, version):
    files, body = [], b""
    for slot, kind, data in things(folder):
        small = zlib.compress(data, 9)
        squeezed = len(small) < len(data) * 0.97
        put = small if squeezed else data
        files.append({"slot": slot, "kind": kind, "at": len(body), "bytes": len(put), "open": len(data), "squeezed": squeezed, "sha256": hashlib.sha256(put).hexdigest()})
        body += put
    if not files: sys.exit("%s: nothing is in it" % folder)
    head = json.dumps({"format": 1, "id": id_, "version": version, "files": files}, separators=(",", ":")).encode()
    return b"QCT1" + struct.pack("<I", len(head)) + head + body, [f["slot"] for f in files]

def profile(id_):
    path = os.path.join(ROOT, "themes", id_, "profile.tres")
    return path, open(path, encoding="utf-8").read()

def of_theme(id_):
    text = profile(id_)[1]
    version = re.search(r'^version = "([^"]*)"', text, re.M)
    return pack(os.path.join(ROOT, "themes", id_, "pack"), id_, version.group(1) if version else "0.1.0")

def say_in_profile(text, slots):
    line = "from_pack = PackedStringArray(%s)" % ", ".join('"%s"' % s for s in slots)
    if re.search(r"^from_pack = .*$", text, re.M): return re.sub(r"^from_pack = .*$", lambda m: line, text, flags=re.M)
    return text.rstrip("\n") + "\n" + line + "\n"

def icon_lines():
    lines = {os.path.splitext(os.path.basename(p))[0]: open(p, encoding="utf-8").read().strip() for p in sorted(glob.glob(os.path.join(ROOT, "assets", "icons", "*.svg")))}
    return json.dumps(lines, ensure_ascii=False, indent=1) + "\n"

def main():
    a = argparse.ArgumentParser()
    a.add_argument("id_", nargs="?"); a.add_argument("--check", action="store_true"); a.add_argument("--icons", action="store_true"); a.add_argument("--from", dest="src"); a.add_argument("--id"); a.add_argument("--version", default="0.1.0"); a.add_argument("--out")
    o = a.parse_args()
    if o.src:
        data, slots = pack(o.src, o.id, o.version)
        open(o.out, "wb").write(data)
        print(json.dumps({"file": os.path.basename(o.out), "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(), "slots": slots}))
        return
    if o.icons:
        open(os.path.join(ROOT, "data", "icon_lines.json"), "w", encoding="utf-8").write(icon_lines())
        return
    book = os.path.join(ROOT, "data", "themes.json")
    text = open(book, encoding="utf-8").read()
    all_ = json.loads(text)
    if o.check:
        bad = 0
        named = set()
        for t in all_["themes"]:
            if "pack" not in t: continue
            named.add(t["pack"]["file"])
            path = os.path.join(ROOT, "packs", t["pack"]["file"])
            data, slots = of_theme(t["id"])
            same = os.path.exists(path) and open(path, "rb").read() == data and hashlib.sha256(data).hexdigest() == t["pack"]["sha256"] and len(data) == t["pack"]["bytes"]
            same = same and say_in_profile(profile(t["id"])[1], slots) == profile(t["id"])[1]
            print("%s %-18s %7.2f MB, %d things" % ("ok  " if same else "FAIL", t["id"], len(data) / 1048576, len(slots)))
            bad += 0 if same else 1
        if open(os.path.join(ROOT, "data", "icon_lines.json"), encoding="utf-8").read() != icon_lines(): print("FAIL data/icon_lines.json is not what assets/icons has: --icons"); bad += 1
        for path in glob.glob(os.path.join(ROOT, "packs", "*.pack")):
            if os.path.basename(path) not in named: print("FAIL %s belongs to no theme" % os.path.basename(path)); bad += 1
        print("packs %s" % ("OK" if bad == 0 else "FAILED"))
        sys.exit(1 if bad else 0)
    data, slots = of_theme(o.id_)
    if len(data) > BUDGET: sys.exit("%s: %.2f MB, and a pack may have %.2f" % (o.id_, len(data) / 1048576, BUDGET / 1048576))
    sha = hashlib.sha256(data).hexdigest()
    name = "%s-%s.pack" % (o.id_, sha[:8])
    os.makedirs(os.path.join(ROOT, "packs"), exist_ok=True)
    for old in glob.glob(os.path.join(ROOT, "packs", o.id_ + "-*.pack")):
        if os.path.basename(old) != name: os.remove(old)
    open(os.path.join(ROOT, "packs", name), "wb").write(data)
    line = re.search(r'^  \{"id": "%s".*$' % re.escape(o.id_), text, re.M)
    if not line: sys.exit("data/themes.json has no %s" % o.id_)
    entry = json.loads(line.group(0).strip().rstrip(","))
    entry["pack"] = {"file": name, "bytes": len(data), "sha256": sha}
    open(book, "w", encoding="utf-8").write(text.replace(line.group(0), "  " + json.dumps(entry, ensure_ascii=False) + ("," if line.group(0).endswith(",") else "")))
    path, was = profile(o.id_)
    open(path, "w", encoding="utf-8").write(say_in_profile(was, slots))
    print("%s: %.2f MB, %d things" % (name, len(data) / 1048576, len(slots)))

main()
