"""One-command rebuild of Link's art: drives Blender 4.5 headless in parallel (plain Python + Pillow).

    python link_build.py clips <render_dir> [names|batch|all] [--jobs 4] [--dirs 0,1,2,3,4,5,6,7] [--samples 16]
        render clips (names, link_clips.BATCHES names like B1, or all) split over parallel Blender processes
    python link_build.py sheets <render_dir>      pack the rendered clips -> ../sprites/*.webp + ../sprite.json
    python link_build.py props <render_dir>       render + pack the props -> ../props/*.webp + props.json
    python link_build.py icons <render_dir>       render + pack the icons and the portrait -> ../icons/*.png, ../portrait.png
    python link_build.py blend                    save link.blend (model, rig, every clip as an Action)
    python link_build.py all <render_dir>         everything above, in that order

<render_dir> should be outside the repo (e.g. %TEMP%\\link_render). Set BLENDER to override the
Blender executable path.
"""
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
CHAR = os.path.dirname(HERE)
BLENDER = os.environ.get("BLENDER", r"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe")


def blender(script, *args, log=None):
    cmd = [BLENDER, "-b", "--factory-startup", "-P", os.path.join(HERE, script), "--", *args]
    if log:
        with open(log, "w", encoding="utf-8", errors="replace") as fh:
            return subprocess.Popen(cmd, stdout=fh, stderr=subprocess.STDOUT)
    return subprocess.Popen(cmd)


def clip_list(names):
    out = subprocess.run([BLENDER, "-b", "--factory-startup", "-P", os.path.join(HERE, "link_render.py"), "--", "list", names],
                         capture_output=True, text=True, errors="replace").stdout
    clips = []
    for line in out.splitlines():
        if line.startswith("CLIPINFO "):
            _, name, frames = line.split()
            clips.append((name, int(frames)))
    return clips


def render_clips(render_dir, names="all", jobs=4, dirs="0,1,2,3,4,5,6,7", samples=16):
    os.makedirs(render_dir, exist_ok=True)
    clips = clip_list(names)
    if not clips:
        sys.exit(f"no clips match {names!r}")
    bins = [[] for _ in range(max(1, min(jobs, len(clips))))]
    load = [0] * len(bins)
    for name, frames in sorted(clips, key=lambda c: -c[1]):          # longest first onto the least loaded process
        i = load.index(min(load))
        bins[i].append(name)
        load[i] += frames
    t0 = time.time()
    procs = []
    for i, b in enumerate(bins):
        log = os.path.join(render_dir, f"log_job{i}.txt")
        procs.append((blender("link_render.py", "clips", render_dir, "=" + ",".join(b), dirs, str(samples), log=log), log))
    for p, log in procs:
        p.wait()
        with open(log, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if line.startswith(("CLIP ", "IK WARNING")) or "Error" in line or "Traceback" in line:
                    print(line.rstrip())
    print(f"rendered {len(clips)} clips in {time.time() - t0:.0f}s with {len(bins)} processes")


def run_py(script, *args):
    subprocess.run([sys.executable, os.path.join(HERE, script), *args], check=True)


def main(argv):
    cmd = argv[0] if argv else "help"
    opts = {"--jobs": "4", "--dirs": "0,1,2,3,4,5,6,7", "--samples": "16"}
    pos = []
    i = 1
    while i < len(argv):
        if argv[i] in opts:
            opts[argv[i]] = argv[i + 1]
            i += 2
        else:
            pos.append(argv[i])
            i += 1
    if cmd == "clips":
        render_clips(pos[0], pos[1] if len(pos) > 1 else "all", int(opts["--jobs"]), opts["--dirs"], int(opts["--samples"]))
    elif cmd == "sheets":
        run_py("link_sheets.py", pos[0], CHAR)
    elif cmd == "props":
        out = os.path.join(pos[0], "props")
        p = blender("link_props.py", "render", out)
        p.wait()
        run_py("link_props.py", "pack", out, CHAR)
    elif cmd == "icons":
        out = os.path.join(pos[0], "icons")
        p = blender("link_icons.py", "render", out)
        p.wait()
        run_py("link_icons.py", "pack", out, CHAR)
    elif cmd == "blend":
        p = blender("link_render.py", "blend", os.path.join(HERE, "link.blend"), "all")
        p.wait()
    elif cmd == "all":
        main(["clips", pos[0], "all", "--jobs", opts["--jobs"]])
        main(["sheets", pos[0]])
        main(["props", pos[0]])
        main(["icons", pos[0]])
        main(["blend"])
    else:
        print(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
