"""Packs Link's rendered frames into sprite sheets and writes characters/link/sprite.json.

    python link_sheets.py <render_dir> <character_dir>
    python link_sheets.py <render_dir> <character_dir> --merge
    python link_sheets.py marks <meta.json> <character_dir>

<render_dir> is what `blender -b --factory-startup -P link_render.py -- clips <render_dir> all` produced
(one folder of <direction>_<frame>.png per clip plus manifest.json). Each clip becomes one WebP
sheet in <character_dir>/sprites/ (columns = frames, rows = the 8 directions), cropped to the
clip's union alpha box + 2 px, with "anchor" = where his feet are in the frame - exactly like
characters/clorinde/art/clorinde_sheets.py. The whole sprite block is written to
<character_dir>/sprite.json (character.json says "sprite": "sprite.json"). Variants "name#n"
become a list under "name", in order. Sheets of clips that no longer exist are removed. Needs Pillow.

`marks` updates sprite.json in place without repacking: the global keys and every clip's marks
(hit, land, strike, trail, ...) from `link_render.py -- meta <meta.json>`; the frame counts must match.
`--merge` packs only the clips of a partial render and replaces / adds their entries, keeping the rest.
Both modes check <character_dir>/sockets.json (CONTRACT §7) against the animations.
"""
import json
import os
import sys

from PIL import Image

SCALE = 1.0             # in-game scale (the frames are rendered at the size they are shown)
GROUND = 49             # the engine's ground point is 0.75 x the champion radius (65) below the unit's origin
DIRS = 8
PAD = 2
SHEET_LIMIT = 4 * 1024 * 1024
# CONTRACT §3 (v2) global keys: shown direction turn rate (deg/s), cross-fade when walking cuts an action (s), socket file
GLOBALS = {"turn_rate": 1440, "blend_out": 0.16, "sockets": "sockets.json"}
# Clip.extra keys copied into the clip's entry (CONTRACT §3-4)
EXTRA_KEYS = ("loop_from", "strike", "trail", "move_variant", "while_moving")


def sheet_file(name):
    return name.replace("@", "_").replace("#", "_") + ".webp"


def clip_marks(c):
    """hit / land and the Clip.extra keys of a manifest clip entry, checked against the CONTRACT §3-4 rules."""
    name, n, hit = c["name"], c["frames"], c.get("hit")
    out = {}
    if hit is not None:
        out["hit"] = hit
    if c.get("land") is not None:
        out["land"] = c["land"]
    ex = dict(c.get("extra") or {})
    unknown = set(ex) - set(EXTRA_KEYS)
    if unknown:
        raise ValueError(f"{name}: unknown extra keys {sorted(unknown)}")
    s = ex.get("strike")
    if s is not None and not (hit is not None and hit > 1 and 1 <= s <= hit):
        raise ValueError(f"{name}: strike {s} must be in [1, hit] (hit {hit} > 1)")
    tr = ex.get("trail")
    if tr is not None and not (0 <= tr["from"] <= tr["to"] < n and tr["fade"] > 0):
        raise ValueError(f"{name}: trail {tr} outside the clip's {n} frames")
    if "move_variant" in ex and not isinstance(ex["move_variant"], str):
        raise ValueError(f"{name}: move_variant must be a clip name")
    out.update((k, ex[k]) for k in EXTRA_KEYS if k in ex)
    return out


def pack_clip(render_dir, c, out_dir, ax, ay, px_per_m):
    src = os.path.join(render_dir, c["dir"])
    n = c["frames"]
    frames = [[Image.open(os.path.join(src, f"{d}_{f:02d}.png")).convert("RGBA") for f in range(n)] for d in range(DIRS)]
    box = None
    for row in frames:
        for im in row:
            b = im.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
            if b:
                box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    x0, y0 = max(box[0] - PAD, 0), max(box[1] - PAD, 0)
    x1, y1 = min(box[2] + PAD, frames[0][0].width), min(box[3] + PAD, frames[0][0].height)
    w, h = x1 - x0, y1 - y0
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    for d, row in enumerate(frames):
        for f, im in enumerate(row):
            sheet.paste(im.crop((x0, y0, x1, y1)), (f * w, d * h))
    file = sheet_file(c["name"])
    path = os.path.join(out_dir, file)
    sheet.save(path, "WEBP", quality=78, alpha_quality=65, method=6)
    a = {"sheet": "sprites/" + file, "frame_width": w, "frame_height": h, "frames": n, "fps": c["fps"],
         "anchor": [round(ax - x0, 1), round(ay - y0, 1)]}
    mk = clip_marks(c)
    a.update((k, mk.pop(k)) for k in ("hit", "land") if k in mk)
    if c.get("stride"):
        a["speed"] = round(c["stride"] * px_per_m * SCALE * c["fps"] / n)
    a.update(mk)
    top = ay - min(im.getbbox()[1] for row in frames for im in row if im.getbbox())
    return a, path, top


def write_json(path, spec):
    """One line per animation (like the sprite block in Clorinde's character.json)."""
    head = {k: v for k, v in spec.items() if k != "animations"}
    lines = ["{" + json.dumps(head)[1:-1] + ",", ' "animations": {']
    items = list(spec["animations"].items())
    for i, (name, a) in enumerate(items):
        end = "," if i < len(items) - 1 else ""
        if isinstance(a, list):
            lines.append(f'  "{name}": [')
            for j, v in enumerate(a):
                lines.append("   " + json.dumps(v) + ("," if j < len(a) - 1 else ""))
            lines.append("  ]" + end)
        else:
            lines.append(f'  "{name}": ' + json.dumps(a) + end)
    lines += [" }", "}"]
    text = "\n".join(lines) + "\n"
    json.loads(text)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def main(render_dir, char_dir):
    with open(os.path.join(render_dir, "manifest.json")) as fh:
        man = json.load(fh)
    ax, ay = man["anchor"]
    out_dir = os.path.join(char_dir, "sprites")
    os.makedirs(out_dir, exist_ok=True)
    anims = {}
    top = 0
    used = set()
    total = 0
    for c in man["clips"]:
        a, path, ctop = pack_clip(render_dir, c, out_dir, ax, ay, man["px_per_m"])
        used.add(os.path.basename(path))
        size = os.path.getsize(path)
        total += size
        name = c["name"]
        base = name.split("#")[0]
        if "#" in name:
            if not isinstance(anims.get(base), list):
                anims[base] = [anims[base]] if base in anims else []
            anims[base].append(a)
        else:
            if isinstance(anims.get(base), list):
                anims[base].insert(0, a)
            else:
                anims[name] = a
        if name == "idle":
            top = round(ctop)
        warn = "  <-- OVER 4 MB" if size > SHEET_LIMIT else ""
        print(f"{name}: {a['frame_width']}x{a['frame_height']} x {a['frames']} frames -> {os.path.basename(path)} ({size // 1024} KB){warn}")
    for f in os.listdir(out_dir):
        if f.endswith(".webp") and f not in used:
            os.remove(os.path.join(out_dir, f))
            print("removed stale", f)
    spec = {"directions": DIRS, "scale": SCALE, "offset": [0, GROUND], "top": top, "blend": 0.1, "filter": "linear", "shadow": False,
            **GLOBALS, "animations": anims}
    write_json(os.path.join(char_dir, "sprite.json"), spec)
    print(f"sprite.json: {len(anims)} animations, top {top}, sheets {total / 1024 / 1024:.2f} MB")
    check_sockets(char_dir, spec)


def merge(render_dir, char_dir):
    """Partial pack: only the clips in <render_dir>'s manifest are packed and replace (or are added to) their
    entries in the existing sprite.json; every other entry and sheet is left as it is."""
    with open(os.path.join(render_dir, "manifest.json")) as fh:
        man = json.load(fh)
    path = os.path.join(char_dir, "sprite.json")
    with open(path, encoding="utf-8") as fh:
        spec = json.load(fh)
    ax, ay = man["anchor"]
    out_dir = os.path.join(char_dir, "sprites")
    anims = spec["animations"]
    order = list(anims)
    for c in man["clips"]:
        a, sheet, ctop = pack_clip(render_dir, c, out_dir, ax, ay, man["px_per_m"])
        name = c["name"]
        base, _, var = name.partition("#")
        i = int(var) if var else 0
        old = anims.get(base)
        if isinstance(old, list):
            old += [None] * (i + 1 - len(old))
            old[i] = a
        elif i:
            anims[base] = [old] + [None] * (i - 1) + [a]
        else:
            anims[base] = a
        if base not in order:
            prev = [n.split("#")[0] for n in (x["name"] for x in man["clips"])]
            j = prev.index(base)
            after = next((p for p in reversed(prev[:j]) if p in order), None)
            order.insert(order.index(after) + 1 if after else len(order), base)
        if name == "idle":
            spec["top"] = round(ctop)
        print(f"{name}: {a['frame_width']}x{a['frame_height']} x {a['frames']} frames -> {os.path.basename(sheet)} "
              f"({os.path.getsize(sheet) // 1024} KB)")
    for base in order:
        if isinstance(anims[base], list) and None in anims[base]:
            raise SystemExit(f"{base}: variant list has a gap")
    head = {k: v for k, v in spec.items() if k != "animations"}
    head.update(GLOBALS)
    spec = {**head, "animations": {n: anims[n] for n in order}}
    write_json(path, spec)
    print(f"sprite.json: {len(man['clips'])} clips merged, {len(order)} animations, top {spec['top']}")
    check_sockets(char_dir, spec)


def entries(spec):
    """(clip name with #n for variants, its sprite.json entry) in order."""
    for name, a in spec["animations"].items():
        if isinstance(a, list):
            for i, v in enumerate(a):
                yield (f"{name}#{i}" if i else name), v
        else:
            yield name, a


def check_sockets(char_dir, spec):
    """Every animation must be in sockets.json with the same frame count, and trails need a blade path."""
    path = os.path.join(char_dir, spec.get("sockets", GLOBALS["sockets"]))
    if not os.path.exists(path):
        print(f"WARNING: {path} is missing: run `python link_build.py sockets`")
        return False
    with open(path) as fh:
        clips = json.load(fh)["clips"]
    bad = []
    for name, a in entries(spec):
        s = clips.get(name)
        if s is None or s["frames"] != a["frames"]:
            bad.append(f"{name} (sprite {a['frames']} frames, sockets {s and s['frames']})")
        elif "trail" in a and not ("blade" in s and s["blade"]["from"] <= a["trail"]["from"] and a["trail"]["to"] <= s["blade"]["to"]):
            bad.append(f"{name} (trail not covered by the blade path)")
    if bad:
        print("WARNING: sockets.json is out of date for: " + ", ".join(bad) + " -> run `python link_build.py sockets`")
    else:
        print(f"sockets.json matches all {len(list(entries(spec)))} animations")
    return not bad


def marks(meta_path, char_dir):
    """Update sprite.json in place (no repack): global keys + each clip's marks from `link_render.py -- meta`."""
    path = os.path.join(char_dir, "sprite.json")
    with open(path, encoding="utf-8") as fh:
        spec = json.load(fh)
    with open(meta_path) as fh:
        meta = {c["name"]: c for c in json.load(fh)["clips"]}
    mark_keys = ("hit", "land") + EXTRA_KEYS
    changed = 0
    for name, a in entries(spec):
        c = meta.get(name)
        if c is None:
            continue
        if c["frames"] != a["frames"] or c["fps"] != a["fps"]:
            raise SystemExit(f"{name}: sprite.json has {a['frames']}@{a['fps']}, the clip {c['frames']}@{c['fps']}: re-render and repack instead")
        mk = clip_marks(c)
        old = {k: a[k] for k in mark_keys if k in a}
        base = {k: v for k, v in a.items() if k not in mark_keys}
        speed = base.pop("speed", None)
        a.clear()
        a.update(base)
        a.update((k, mk.pop(k)) for k in ("hit", "land") if k in mk)
        if speed is not None:
            a["speed"] = speed
        a.update(mk)
        new = {k: a[k] for k in mark_keys if k in a}
        if new != old:
            changed += 1
            print(f"{name}: {old} -> {new}")
    head = {k: v for k, v in spec.items() if k != "animations"}
    head.update(GLOBALS)
    spec = {**head, "animations": spec["animations"]}
    write_json(path, spec)
    print(f"sprite.json: marks of {changed} clips updated, global keys {GLOBALS}")
    check_sockets(char_dir, spec)


if __name__ == "__main__":
    if sys.argv[1] == "marks":
        marks(sys.argv[2], sys.argv[3])
    elif len(sys.argv) > 3 and sys.argv[3] == "--merge":
        merge(sys.argv[1], sys.argv[2])
    else:
        main(sys.argv[1], sys.argv[2])
