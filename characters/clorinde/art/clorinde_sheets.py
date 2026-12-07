"""Packs the rendered frames into sprite sheets, writes sockets.json and updates the sprite block of character.json.

    python clorinde_sheets.py <render_dir> <character_dir>

<render_dir> is what `blender -b -P clorinde_render.py -- clips <render_dir> <all|name,name>` produced
(one folder of <direction>_<frame>.png per clip plus manifest.json). Each clip becomes one webp sheet
(columns = frames, rows = the 8 directions), cropped to the clip's bounding box; its "anchor" is
where her feet are in the frame.

The pack is incremental, per animation family (the clip name before "#": "attack" and "attack#slash"
are the family "attack", one JSON key that is a list when it has variants):
- families whose frame folders are in <render_dir> are packed again (all variants of a family must
  have been rendered, in all 8 directions; otherwise nothing is written and you get an error);
- families that were not rendered keep their entry in character.json and their sheets as they are;
- animations whose family no longer exists (not in the manifest's "all" list) are removed, and so is
  every *.webp in <character_dir>/sprites that the new sprite block does not use;
- "top" (health bar height) is measured again only when "idle" was rendered.
So `clips <render_dir> cast_q,cast_w` followed by this script replaces just those two animations.

<character_dir>/sockets.json (the sprite's "sockets") is written for every animation of the new sprite block, also the
ones that were not rendered, from <render_dir>/sockets_raw.json (`blender -b -P clorinde_render.py -- sockets
<render_dir>`: where the muzzle, the sword's tip and base and the chest are in every frame and direction, in pixels from
the anchor, plus the path of the blade for clips with a "trail"). Its keys are the game's clip keys: the animation's
name, and "<name>#<index in the list>" for the variants after the first ("attack#slash" is "attack#1"). The pack stops
before anything is written if an animation has no socket data, another number of frames, a "trail" without a blade
path, or socket data that was baked from other poses than the rendered frames (run `sockets` again).

The sheets and sockets.json are made in <render_dir>/sheets first and moved over at the end, together with the JSON.
Only the "sprite" block of <character_dir>/character.json is replaced (see set_sprite_json.py), and
portrait.png is made from <render_dir>/portrait_raw.png if present. Needs Pillow.
"""
import glob
import json
import os
import shutil
import sys
import time
import zlib

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from PIL import Image

SCALE = 1.0             # in-game scale (the frames are rendered at the size they are shown)
GROUND = 49             # the engine's ground point is 0.75 x the champion radius (65) below the unit's origin
DIRS = 8
PAD = 2
BLEND = 0.1             # seconds of cross-fade between animations / directions
BLEND_OUT = 0.16        # cross-fade when walking cuts an action short
TURN_RATE = 1440        # degrees per second the sprite turns through the rows in between
SOCKETS = "sockets.json"            # in the character folder, the sprite's "sockets"
SOCKETS_RAW = "sockets_raw.json"    # in the render folder, from `clorinde_render.py -- sockets`
ORDER = ["idle", "run", "run_start", "run_stop", "attack", "cast_q", "cast_w", "cast_e", "cast_e_recast", "cast_e_pact", "cast_r",
         "cast_r_end", "hurt", "stun", "death", "spawn", "recall", "fidget",
         "idle@vigil", "run@vigil", "run_start@vigil", "run_stop@vigil", "attack@vigil", "cast_q@vigil", "cast_w@vigil",
         "cast_r_end@vigil", "hurt@vigil", "exit@vigil"]


def family(name):
    return name.split("#")[0]


def _variant_key(name):
    """"attack", "attack#slash", "attack@vigil#3": variants ("#...") of an animation become a list, in this order."""
    tail = name.split("#", 1)[1] if "#" in name else ""
    return (0, 0) if tail == "" else ((1, int(tail)) if tail.isdigit() else (1, 0))


def sheet_file(name):
    return name.replace("@", "_").replace("#", "_") + ".webp"


def rendered_families(render_dir, man):
    """{family: [manifest clips, variants in list order]} of the families whose frames are in render_dir."""
    if "all" not in man:
        raise SystemExit("manifest.json has no \"all\" list: render with the current clorinde_render.py first")
    by_name = {c["name"]: c for c in man["clips"]}
    out = {}
    for fam in dict.fromkeys(family(n) for n in man["all"]):
        members = [n for n in man["all"] if family(n) == fam]
        have = [n for n in members if n in by_name and os.path.isdir(os.path.join(render_dir, by_name[n]["dir"]))]
        if not have:
            continue
        if len(have) < len(members):
            lost = ", ".join(n for n in members if n not in have)
            raise SystemExit(f"\"{fam}\" is only partly rendered ({lost} missing): the variants of an animation are packed together, "
                             f"render them with `clips <render_dir> {fam}`")
        clips = sorted((by_name[n] for n in members), key=lambda c: _variant_key(c["name"]))
        for c in clips:
            lost = [f"{d}_{f:02d}.png" for d in range(DIRS) for f in range(c["frames"])
                    if not os.path.exists(os.path.join(render_dir, c["dir"], f"{d}_{f:02d}.png"))]
            if lost:
                raise SystemExit(f"\"{c['name']}\": {len(lost)} of {DIRS * c['frames']} frames are missing in {c['dir']} (e.g. {lost[0]}): "
                                 f"render all {DIRS} directions, or delete that folder to keep the animation as it is packed now")
        out[fam] = clips
    return out


def pack_clip(render_dir, c, man, out_dir):
    """One sheet for the clip in out_dir -> (its animation entry, sheet file name, pixels from the anchor to the top of her head)."""
    ax, ay = man["anchor"]
    src = os.path.join(render_dir, c["dir"])
    n = c["frames"]
    frames = [[Image.open(os.path.join(src, f"{d}_{f:02d}.png")) for f in range(n)] for d in range(DIRS)]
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
    sheet.save(os.path.join(out_dir, file), "WEBP", quality=78, alpha_quality=65, method=6)
    a = {"sheet": "sprites/" + file, "frame_width": w, "frame_height": h, "frames": n, "fps": c["fps"],
         "anchor": [round(ax - x0, 1), round(ay - y0, 1)]}
    if c.get("hit") is not None:
        a["hit"] = c["hit"]
    if c.get("land") is not None:
        a["land"] = c["land"]
    if c.get("stride"):
        a["speed"] = round(c["stride"] * man["px_per_m"] * SCALE * c["fps"] / n)
    a.update(c.get("extra") or {})
    top = round(ay - y0 - (min(im.getbbox()[1] for row in frames for im in row) - y0))
    for row in frames:
        for im in row:
            im.close()
    print(f"{c['name']}: {w}x{h} x {n} frames -> {file} ({os.path.getsize(os.path.join(out_dir, file)) // 1024} KB)")
    return a, file, top


def socket_clips(raw, anims, man, packed):
    """The "clips" of sockets.json for the sprite block `anims`: {the game's clip key: socket data of that clip}.
    Stops with every problem it finds (see the top of this file)."""
    by_name = {c["name"]: c for c in man["clips"]}
    size = len(raw["names"]) * 3
    out, bad = {}, []
    for fam, a in anims.items():
        entries = a if isinstance(a, list) else [a]
        members = sorted((n for n in man["all"] if family(n) == fam), key=_variant_key)
        if len(members) != len(entries):
            bad.append(f"{fam}: {len(entries)} animations in the sprite block but {len(members)} clips ({', '.join(members)})")
            continue
        for i, (name, e) in enumerate(zip(members, entries)):
            sk = raw["clips"].get(name)
            if not isinstance(sk, dict):
                bad.append(f"{name}: no socket data")
                continue
            if sk.get("frames") != e["frames"] or len(sk["d"]) != DIRS or any(len(row) != e["frames"] * size for row in sk["d"]):
                bad.append(f"{name}: socket data for {sk.get('frames')} frames, the animation has {e['frames']}")
                continue
            crc = by_name[name].get("sockets_crc") if fam in packed else None
            if crc is not None and crc != zlib.crc32(json.dumps(sk["d"], separators=(",", ":")).encode()):
                bad.append(f"{name}: the socket data was baked from other poses than the rendered frames")
                continue
            entry = {"frames": sk["frames"], "d": sk["d"]}
            tr = e.get("trail")
            if tr:
                b = sk.get("blade")
                n = ((b["to"] - b["from"]) * b["sub"] + 1) * 6 if b else 0
                if not b or b["from"] > tr["from"] or b["to"] < tr["to"] or len(b["d"]) != DIRS or any(len(row) != n for row in b["d"]):
                    bad.append(f"{name}: \"trail\" {tr['from']}..{tr['to']} without a blade path over those frames")
                    continue
                entry["blade"] = b
            out[fam if i == 0 else f"{fam}#{i}"] = entry
    if bad:
        raise SystemExit(f"{SOCKETS_RAW} does not fit the animations (render with the current clorinde_render.py, then run "
                         "`blender -b -P clorinde_render.py -- sockets <render_dir>`):\n  " + "\n  ".join(bad))
    return out


def write_sockets(path, names, clips):
    """Compact JSON, one clip per line."""
    head = json.dumps({"version": 1, "names": names}, separators=(",", ":"))
    text = head[:-1] + ',"clips":{\n' + ",\n".join(json.dumps(k) + ":" + json.dumps(v, separators=(",", ":")) for k, v in clips.items()) + "\n}}\n"
    json.loads(text)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    return len(text)


def sheets_of(anims):
    return {v["sheet"] for a in anims.values() for v in (a if isinstance(a, list) else [a])}


def _retry(action, *args):
    """File operations in the character folder: wait a moment if the running game has the file open."""
    for _ in range(40):
        try:
            return action(*args)
        except PermissionError:
            time.sleep(0.25)
    return action(*args)


def _move(src, dst):
    try:
        os.replace(src, dst)
    except PermissionError:
        raise
    except OSError:                                         # another drive
        shutil.copyfile(src, dst)
        os.remove(src)


def main(render_dir, char_dir):
    with open(os.path.join(render_dir, "manifest.json")) as fh:
        man = json.load(fh)
    char_path = os.path.join(char_dir, "character.json")
    with open(char_path, encoding="utf-8") as fh:
        old = json.load(fh).get("sprite")
    old = old if isinstance(old, dict) else {}
    old_anims = old.get("animations") or {}
    raw_path = os.path.join(render_dir, SOCKETS_RAW)
    if not os.path.exists(raw_path):
        raise SystemExit(f"{raw_path} is missing: run `blender -b -P clorinde_render.py -- sockets <render_dir>` first")
    with open(raw_path) as fh:
        raw = json.load(fh)
    packed = rendered_families(render_dir, man)             # checks every frame before anything is written
    known = {family(n) for n in man["all"]}
    stage = os.path.join(render_dir, "sheets")
    os.makedirs(stage, exist_ok=True)
    anims, files = {}, []
    top = old.get("top", 0)
    for fam, clips in packed.items():
        entries = []
        for c in clips:
            a, file, clip_top = pack_clip(render_dir, c, man, stage)
            entries.append(a)
            files.append(file)
            if c["name"] == "idle":
                top = clip_top
        anims[fam] = entries if any("#" in c["name"] for c in clips) else entries[0]
    for name, a in old_anims.items():
        if name in anims:
            continue
        if name in known:
            anims[name] = a                                 # not rendered this time: stays exactly as it is
        else:
            print(f"removed: {name} (no such clip any more)")
    for fam in sorted(known - set(anims)):
        print(f"WARNING: {fam} is neither rendered nor in character.json")
    anims = {k: anims[k] for k in sorted(anims, key=lambda k: ORDER.index(k) if k in ORDER else len(ORDER))}
    spec = {"directions": DIRS, "scale": SCALE, "offset": [0, GROUND], "top": top, "blend": BLEND, "blend_out": BLEND_OUT,
            "sockets": SOCKETS, "turn_rate": TURN_RATE, "filter": "linear", "shadow": False, "animations": anims}
    sockets = socket_clips(raw, anims, man, packed)         # stops here if they do not fit: nothing is written yet
    size = write_sockets(os.path.join(stage, SOCKETS), raw["names"], sockets)
    with open(os.path.join(render_dir, "sprite.json"), "w") as fh:
        json.dump(spec, fh, indent=1)
    out_dir = os.path.join(char_dir, "sprites")
    os.makedirs(out_dir, exist_ok=True)
    for file in files:
        _retry(_move, os.path.join(stage, file), os.path.join(out_dir, file))
    _retry(_move, os.path.join(stage, SOCKETS), os.path.join(char_dir, SOCKETS))
    print(f"{SOCKETS}: {len(sockets)} clips, {sum('blade' in v for v in sockets.values())} with a blade path, {size // 1024} KB")
    import set_sprite_json
    set_sprite_json.main(os.path.join(render_dir, "sprite.json"), char_path)
    used = {os.path.normcase(os.path.normpath(os.path.join(char_dir, s))) for s in sheets_of(anims)}
    for path in sorted(glob.glob(os.path.join(out_dir, "*.webp"))):
        if os.path.normcase(os.path.normpath(path)) not in used:
            _retry(os.remove, path)
            print("deleted unused sheet:", os.path.basename(path))
    for s in sorted(sheets_of(anims)):
        if not os.path.exists(os.path.join(char_dir, s)):
            print(f"WARNING: {s} is used by character.json but does not exist")
    kept = [k for k in anims if k not in packed]
    print(f"packed {len(packed)} animations ({len(files)} sheets), kept {len(kept)} as they were")
    raw = os.path.join(render_dir, "portrait_raw.png")
    if os.path.exists(raw):
        make_portrait(raw, os.path.join(char_dir, "portrait.png"))


def make_portrait(raw, out, size=128):
    """Bust render over a dark violet radial gradient."""
    im = Image.open(raw).convert("RGBA")
    n = im.width
    bg = Image.new("RGBA", (n, n))
    px = bg.load()
    for y in range(n):
        for x in range(n):
            d = min(((x - n * 0.5) ** 2 + (y - n * 0.42) ** 2) ** 0.5 / (n * 0.7), 1.0)
            px[x, y] = (int(74 - 60 * d), int(58 - 48 * d), int(118 - 94 * d), 255)
    bg.alpha_composite(im)
    bg.resize((size, size), Image.LANCZOS).save(out)
    print("portrait ->", out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
