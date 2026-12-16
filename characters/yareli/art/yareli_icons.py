"""Writes Yareli's ability icons (characters/yareli/icons/*.svg): original drawings, 64 x 64, in her palette.

    python yareli_icons.py [out_dir]

    passive.svg      Critical Flow / Merulina Guardian: a drop in full flow carrying a spark, cradled by mint
    q.svg            Toxocyst Overdrive: an over-pressured reservoir bulb throwing three needle shots (coral)
    w.svg            Merulina: the board riding a crest
    w_dismount.svg   Dismiss Merulina: the board coming apart into drops
    e.svg            Sea Snares: a bubble with a seeker's ring inside, trailing smaller bubbles
    r.svg            Riptide: a whirlpool seen from above, throwing drops

The game rasterises them with Godot's SVG loader at 64 px and draws them 58 px wide on a dark slot, so they keep
to plain shapes, paths and gradients: no filters, no text, no clipping, no external references.
"""
import math
import os
import sys

WATER = "#4fd6e8"
FOAM = "#d9fbff"
DEEP = "#1f7f96"
NAVY = "#16304a"
SEA = "#2fae9a"
TOXO = "#ff4f7a"
MINT = "#9dffe0"
GOLD = "#ffe9a8"


def f(v):
    """A number as short as SVG allows."""
    s = "%.2f" % v
    return s.rstrip("0").rstrip(".") if "." in s else s


def frame(top, bottom, rim):
    """The tile every icon sits on: a rounded square with a vertical gradient and a thin inner rim."""
    return (
        '<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>' % (top, bottom),
        '<rect width="64" height="64" rx="9" fill="url(#bg)"/>'
        '<rect x="1.25" y="1.25" width="61.5" height="61.5" rx="8" fill="none" stroke="%s" stroke-opacity=".6" stroke-width="1.5"/>' % rim,
    )


def svg(defs, body):
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64">\n  <defs>\n    %s\n  </defs>\n  %s\n</svg>\n' % (
        "\n    ".join(defs), "\n  ".join(body))


def star(cx, cy, r, inner=0.36, rot=0.0):
    """A four-pointed spark."""
    pts = []
    for i in range(8):
        a = rot + i * math.pi / 4.0 - math.pi / 2.0
        k = r if i % 2 == 0 else r * inner
        pts.append("%s %s" % (f(cx + math.cos(a) * k), f(cy + math.sin(a) * k)))
    return "M" + "L".join(pts) + "Z"


def needle(ox, oy, ang, start, length, width):
    """A needle shot: a long kite pointing along `ang` (degrees, 0 = right, negative = up)."""
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    px, py = -dy, dx
    b0 = (ox + dx * start, oy + dy * start)
    w = (ox + dx * (start + length * 0.26), oy + dy * (start + length * 0.26))
    tip = (ox + dx * (start + length), oy + dy * (start + length))
    return "M%s %sL%s %sL%s %sL%s %sZ" % (
        f(b0[0]), f(b0[1]), f(w[0] + px * width), f(w[1] + py * width), f(tip[0]), f(tip[1]), f(w[0] - px * width), f(w[1] - py * width)), b0, tip


def board_path():
    """Merulina from above, along +x: pointed nose, swallow tail."""
    return "M24 0C15 -7.2 -6 -8.6 -23 -6.2L-17.5 0L-23 6.2C-6 8.6 15 7.2 24 0Z"


def spiral_arm(cx, cy, phase, r0, turns, w0, samples=26, squash=1.0):
    """One arm of a whirlpool: a ribbon that winds inward from the rim, widest at the rim."""
    left, right = [], []
    for i in range(samples + 1):
        s = i / samples
        ang = phase + s * turns
        r = r0 * (1.0 - s) ** 0.8 + 1.5
        half = w0 * (1.0 - s) ** 1.2 * 0.5 + 0.25
        # the ribbon's normal is close enough to radial for a spiral this tight
        for sign, side in ((1.0, left), (-1.0, right)):
            rr = r + sign * half
            side.append((cx + math.cos(ang) * rr, cy + math.sin(ang) * rr * squash))
    pts = left + right[::-1]
    return "M" + "L".join("%s %s" % (f(x), f(y)) for x, y in pts) + "Z"


def drop(cx, cy, r, ang=-90.0):
    """A falling or flying drop: round at the back... pointed toward `ang` (degrees)."""
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    px, py = -dy, dx
    tip = (cx + dx * r * 2.1, cy + dy * r * 2.1)
    l = (cx + px * r, cy + py * r)
    rr = (cx - px * r, cy - py * r)
    back = (cx - dx * r * 1.25, cy - dy * r * 1.25)
    return "M%s %sQ%s %s %s %sQ%s %s %s %sQ%s %s %s %sZ" % (
        f(tip[0]), f(tip[1]), f(l[0] + dx * r * 0.6), f(l[1] + dy * r * 0.6), f(l[0]), f(l[1]),
        f(back[0] + px * r), f(back[1] + py * r), f(back[0] - px * 0.0), f(back[1]),
        f(rr[0] - dx * r * 0.9), f(rr[1] - dy * r * 0.9), f(tip[0]), f(tip[1]))


# ---------------------------------------------------------------------------------- icons ---

def passive():
    bg, tile = frame("#1e4a66", "#0d2236", "#4fa8c4")
    defs = [bg,
        '<linearGradient id="drop" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#b8f6ff"/><stop offset=".45" stop-color="%s"/>'
        '<stop offset="1" stop-color="%s"/></linearGradient>' % (WATER, DEEP),
        '<linearGradient id="arc" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="%s" stop-opacity=".25"/>'
        '<stop offset=".55" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>' % (MINT, MINT, GOLD)]
    body = [tile,
        # the flow: three streams running in from the left
        '<g fill="none" stroke-linecap="round">'
        '<path d="M4 17C10 14 15 14 21 16" stroke="%s" stroke-width="3" stroke-opacity=".9"/>'
        '<path d="M3 29C8 27 12 27 16 28" stroke="%s" stroke-width="2.8" stroke-opacity=".75"/>'
        '<path d="M6 40C12 37 17 37 23 40" stroke="%s" stroke-width="2.4" stroke-opacity=".55"/></g>' % (FOAM, FOAM, FOAM),
        # the guardian: a mint crescent cradling the drop from below
        '<path d="M17 47C24 58 44 60 55 45" fill="none" stroke="url(#arc)" stroke-width="4.2" stroke-linecap="round"/>',
        # the drop, running to the right: round ahead, its tail drawn out into the stream behind it
        '<path d="M14 24C25 23 31 16 42 16C51 16 57 22.5 57 30.5C57 38.5 51 45 42 45C31 45 26 33 14 24Z" fill="url(#drop)" stroke="%s" stroke-width="2.2" stroke-linejoin="round"/>' % FOAM,
        '<path d="M34 22.5C36 20.5 39 19.5 42.5 19.5" fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-opacity=".9"/>',
        # the spark it carries: critical strike
        '<path d="%s" fill="%s" stroke="#fffdf2" stroke-width=".8" stroke-linejoin="round"/>' % (star(42.5, 31.5, 8.5, 0.3), GOLD),
        '<circle cx="54" cy="52" r="1.8" fill="%s"/><circle cx="12" cy="50" r="1.5" fill="%s" fill-opacity=".7"/>' % (GOLD, MINT)]
    return svg(defs, body)


def q():
    bg, tile = frame("#55162f", "#1d0914", "#d9486e")
    defs = [bg,
        '<radialGradient id="orb" cx=".42" cy=".4" r=".62"><stop offset="0" stop-color="#ffffff"/><stop offset=".3" stop-color="#ffd3dc"/>'
        '<stop offset=".68" stop-color="%s"/><stop offset="1" stop-color="#9c1c43"/></radialGradient>' % TOXO,
        '<radialGradient id="heat" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="%s" stop-opacity=".6"/>'
        '<stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient>' % (TOXO, TOXO)]
    body = [tile, '<circle cx="22" cy="42" r="22" fill="url(#heat)"/>']
    cores = []
    for ang, start, length, width in ((-64, 13, 32, 2.5), (-37, 14, 38, 2.9), (-10, 13, 32, 2.5)):
        d, b0, tip = needle(22, 42, ang, start, length, width)
        body.append('<path d="%s" fill="%s" stroke="#ffc2d0" stroke-width="1" stroke-linejoin="round"/>' % (d, TOXO))
        cores.append('<path d="M%s %sL%s %s" stroke="#ffffff" stroke-width="1.3" stroke-linecap="round"/>' % (
            f(b0[0] + (tip[0] - b0[0]) * 0.14), f(b0[1] + (tip[1] - b0[1]) * 0.14), f(b0[0] + (tip[0] - b0[0]) * 0.6), f(b0[1] + (tip[1] - b0[1]) * 0.6)))
    body += cores
    body += [
        # pressure shaking the bulb
        '<g fill="none" stroke="#ff9db3" stroke-linecap="round" stroke-width="2">'
        '<path d="M6.5 36A16.5 16.5 0 0 0 8 51" stroke-opacity=".9"/><path d="M14 57.5A16.5 16.5 0 0 0 29 57" stroke-opacity=".6"/></g>',
        '<circle cx="22" cy="42" r="11.5" fill="url(#orb)" stroke="#ffe1e8" stroke-width="2"/>',
        '<path d="M15.5 38.5C16.5 35 19.5 33 23 33" fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-opacity=".85"/>',
        '<path d="%s" fill="#ffffff"/>' % star(51, 13, 5.2, 0.3),
        '<path d="%s" fill="#ffd3dc"/>' % star(57, 46, 3.4, 0.32)]
    return svg(defs, body)


def _sea(defs, crest="M3 52C12 43 21 44 30 49C40 54 50 52 61 43"):
    """The crest the board rides (shared by both W icons)."""
    defs.append('<linearGradient id="sea" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="%s" stop-opacity=".95"/>'
        '<stop offset="1" stop-color="%s" stop-opacity=".9"/></linearGradient>' % (WATER, DEEP))
    return ['<path d="%sL61 61L3 61Z" fill="url(#sea)"/>' % crest,
        '<path d="%s" fill="none" stroke="%s" stroke-width="2.4" stroke-linecap="round"/>' % (crest, FOAM),
        '<path d="M10 56C17 52 23 53 28 56" fill="none" stroke="%s" stroke-width="1.6" stroke-linecap="round" stroke-opacity=".55"/>' % FOAM]


def w():
    bg, tile = frame("#1e4a66", "#0d2236", "#4fa8c4")
    defs = [bg,
        '<linearGradient id="deck" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#63dcc6"/><stop offset=".5" stop-color="%s"/>'
        '<stop offset="1" stop-color="%s"/></linearGradient>' % (SEA, DEEP),
        '<radialGradient id="core" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#ffffff"/><stop offset=".5" stop-color="#a9f4ff"/>'
        '<stop offset="1" stop-color="%s"/></radialGradient>' % WATER,
        '<radialGradient id="lift" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="%s" stop-opacity=".55"/>'
        '<stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient>' % (WATER, WATER)]
    body = [tile, '<ellipse cx="32" cy="40" rx="27" ry="9" fill="url(#lift)"/>']
    body += _sea(defs)
    body += [
        # spray off the tail
        '<g fill="%s"><circle cx="8" cy="33" r="2"/><circle cx="13" cy="26" r="1.5"/><circle cx="5" cy="42" r="1.4"/></g>' % FOAM,
        '<g transform="translate(33 27) rotate(-24)">'
        '<path d="%s" fill="url(#deck)" stroke="%s" stroke-width="2.2" stroke-linejoin="round"/>' % (board_path(), FOAM),
        '<path d="M-15 0L18 0" stroke="#bff6ee" stroke-width="1.3" stroke-linecap="round" stroke-opacity=".7"/>'
        '<path d="M-6 -7.6L-11 -11.5L-1 -8Z" fill="%s"/><path d="M-6 7.6L-11 11.5L-1 8Z" fill="%s"/>' % (FOAM, FOAM),
        '<circle cx="3" cy="0" r="5" fill="%s"/><circle cx="3" cy="0" r="3.9" fill="url(#core)"/>' % NAVY,
        '</g>']
    return svg(defs, body)


def w_dismount():
    bg, tile = frame("#1e4a66", "#0d2236", "#4fa8c4")
    defs = [bg]
    body = [tile]
    body += _sea(defs, "M3 54C12 47 21 48 30 52C40 56 50 55 61 48")
    body += [
        # the board, only its outline left, breaking up from the tail
        '<g transform="translate(34 24) rotate(-24)">'
        '<path d="%s" fill="%s" fill-opacity=".28" stroke="%s" stroke-width="2" stroke-linejoin="round" stroke-dasharray="5 3.4" stroke-opacity=".95"/>'
        % (board_path(), WATER, FOAM),
        '<circle cx="3" cy="0" r="3.6" fill="none" stroke="%s" stroke-width="1.5" stroke-opacity=".8"/>' % FOAM,
        '</g>',
        # what it turns into: drops falling back into the sea
        '<g fill="%s" stroke="%s" stroke-width="1" stroke-linejoin="round">' % (WATER, FOAM)
        + "".join('<path d="%s"/>' % drop(x, y, r, 90.0) for x, y, r in ((14, 39, 3.0), (24, 42, 2.4), (36, 38, 3.2), (47, 34, 2.4)))
        + '</g>',
        '<g fill="%s"><circle cx="19" cy="31" r="1.4"/><circle cx="30" cy="34" r="1.2"/><circle cx="43" cy="27" r="1.3"/><circle cx="54" cy="24" r="1.1"/></g>' % FOAM,
        # stepping off: a chevron pointing down
        '<path d="M48 41L54 47L60 41" fill="none" stroke="#ffffff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>']
    return svg(defs, body)


def e():
    bg, tile = frame("#1e4a66", "#0d2236", "#4fa8c4")
    defs = [bg,
        '<radialGradient id="bub" cx=".38" cy=".34" r=".72"><stop offset="0" stop-color="#eafdff" stop-opacity=".75"/>'
        '<stop offset=".5" stop-color="%s" stop-opacity=".6"/><stop offset="1" stop-color="%s" stop-opacity=".95"/></radialGradient>' % (WATER, DEEP),
        '<radialGradient id="halo" cx=".5" cy=".5" r=".5"><stop offset=".6" stop-color="%s" stop-opacity=".0"/>'
        '<stop offset=".85" stop-color="%s" stop-opacity=".45"/><stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient>' % (WATER, WATER, WATER)]
    body = [tile,
        '<circle cx="37" cy="28" r="25" fill="url(#halo)"/>',
        # the smaller bubbles it leaves behind
        '<g fill="%s" fill-opacity=".5" stroke="%s" stroke-width="1.6">'
        '<circle cx="14" cy="47" r="4.6"/><circle cx="7.5" cy="56" r="2.6"/><circle cx="23.5" cy="55" r="2"/></g>' % (WATER, FOAM),
        '<circle cx="37" cy="28" r="19" fill="url(#bub)" stroke="%s" stroke-width="2.4"/>' % FOAM,
        # the seeker's ring: it hunts
        '<g fill="none" stroke="#ffffff" stroke-linecap="round">'
        '<circle cx="37" cy="29" r="6.6" stroke-width="2"/>'
        '<path d="M37 18.5L37 23.5M37 34.5L37 39.5M26.5 29L31.5 29M42.5 29L47.5 29" stroke-width="2"/></g>',
        '<circle cx="37" cy="29" r="1.9" fill="#ffffff"/>',
        # light on its skin
        '<path d="M22.5 22C24.5 15.5 29.5 12 35 11.5" fill="none" stroke="#ffffff" stroke-width="2.6" stroke-linecap="round" stroke-opacity=".95"/>',
        '<path d="M50.5 37C48.5 41.5 45 44.5 41 45.5" fill="none" stroke="%s" stroke-width="1.6" stroke-linecap="round" stroke-opacity=".7"/>' % FOAM]
    return svg(defs, body)


def r():
    bg, tile = frame("#1e4a66", "#0d2236", "#4fa8c4")
    cx, cy = 32.0, 35.0
    defs = [bg,
        '<radialGradient id="pool" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#071725"/><stop offset=".3" stop-color="%s"/>'
        '<stop offset=".8" stop-color="%s"/><stop offset="1" stop-color="%s"/></radialGradient>' % (NAVY, DEEP, WATER),
        '<linearGradient id="arm" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#a9f4ff"/></linearGradient>']
    body = [tile,
        '<circle cx="%s" cy="%s" r="25" fill="url(#pool)" stroke="%s" stroke-width="2.2"/>' % (f(cx), f(cy), FOAM)]
    for i in range(3):
        body.append('<path d="%s" fill="url(#arm)"/>' % spiral_arm(cx, cy, i * math.tau / 3.0 - 1.0, 22.0, 4.5, 5.6))
    for i in range(3):      # thin currents between the arms
        body.append('<path d="%s" fill="#a9f4ff" fill-opacity=".55"/>' % spiral_arm(cx, cy, i * math.tau / 3.0 + 0.05, 20.0, 2.4, 1.7))
    body += [
        '<circle cx="%s" cy="%s" r="3.2" fill="#071725"/>' % (f(cx), f(cy)),
        # it erupts: drops thrown clear of the rim
        '<g fill="%s" stroke="%s" stroke-width=".9" stroke-linejoin="round">' % (WATER, FOAM)
        + "".join('<path d="%s"/>' % drop(x, y, rr, a) for x, y, rr, a in ((32, 8.5, 2.5, -90.0), (13, 11, 2.1, -122.0), (51, 11, 2.1, -58.0)))
        + '</g>']
    return svg(defs, body)


ICONS = {"passive": passive, "q": q, "w": w, "w_dismount": w_dismount, "e": e, "r": r}


def main(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    for name, make in ICONS.items():
        text = make()
        with open(os.path.join(out_dir, name + ".svg"), "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        print("%-16s %5d bytes" % (name + ".svg", len(text)))


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "icons"))
