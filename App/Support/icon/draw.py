#!/usr/bin/env python3
"""Draws needle's icon for every device and the website, and the Apple TV's Top Shelf pictures.
   python3 App/Support/icon/draw.py   (needs magick)

A record has one groove, not rings: it winds inwards while the record turns clockwise. Between two songs it runs
wider for one turn, and at the end it closes into a circle. The needle's tip sits in the groove."""
import json, math, os, subprocess, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TV = os.path.join(HERE, "../../TV/Assets.xcassets")
APP = os.path.join(HERE, "../../needle/Assets.xcassets/AppIcon.appiconset")
DISC, INK, NEEDLE = "#1b1917", "#fff4e6", "#ff7a33"
CX, CY, TIP = 250, 850, (536, 608)
PITCH, GAP, SONG, INNER = 31, 62, 5, 150     # units a turn, units between songs, turns a song, where it ends

def radius(turns):
    """How far out the groove is after some turns, counted from the inside. The wider turn eases in and out."""
    whole, part = divmod(turns, SONG + 1)
    r = INNER + whole * (SONG * PITCH + GAP) + min(part, SONG) * PITCH
    if part > SONG:
        t = part - SONG
        r += GAP * t * 1.0
    return r

def groove(outer):
    # Turned so that the tip lies in it.
    r0, a0 = math.hypot(TIP[0] - CX, TIP[1] - CY), math.atan2(TIP[1] - CY, TIP[0] - CX)
    lo, hi = 0.0, 100.0
    while hi - lo > 1e-9:
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if radius(mid) < r0 else (lo, mid)
    phase, steps, points, i = a0 - lo * math.tau, 90, [], 0
    while True:
        r, a = radius(i / steps), phase + i / steps * math.tau
        points.append(f"{CX + r * math.cos(a):.1f} {CY + r * math.sin(a):.1f}")
        if r > outer: break
        i += 1
    return (f'<g fill="none" stroke="#46433e" stroke-width="6" stroke-linejoin="round"><path d="M' + "L".join(points)
            + f'"/><circle cx="{CX}" cy="{CY}" r="{INNER}"/></g>')

def record(outer): return f'<rect x="-6000" y="-6000" width="12000" height="12000" fill="{DISC}"/>' + groove(outer)
LIGHT = '<path d="M250 850L770 -390L1130 -160Z" fill="url(#l)"/>'
ARM = f'<path d="M1264 -367L1382 -249L604 548L540 612L532 604L586 532Z" fill="{NEEDLE}"/><circle cx="{TIP[0]}" cy="{TIP[1]}" r="15" fill="{INK}"/>'
DEFS = f'<defs><linearGradient id="l" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="{INK}" stop-opacity="0"/><stop offset="1" stop-color="{INK}" stop-opacity=".16"/></linearGradient><clipPath id="c"><rect x="100" y="100" width="824" height="824" rx="185"/></clipPath></defs>'

def svg(w, h, body): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">{DEFS}{body}</svg>'
def png(text, path, clear=False, size=None):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as t: t.write(text)
    subprocess.run(["magick", "-background", "none" if clear else DISC, t.name, *([] if clear else ["-alpha", "off"]), *(["-resize", f"{size}x{size}"] if size else []), "-strip", ("PNG32:" if clear else "PNG24:") + path], check=True)
    os.unlink(t.name)

def apps():
    ios, mac = svg(1024, 1024, record(1200) + LIGHT + ARM), svg(1024, 1024, f'<g clip-path="url(#c)"><g transform="translate(100 100) scale(.8047)">{record(1200)}{LIGHT}{ARM}</g></g>')
    site = svg(1024, 1024, f'<clipPath id="r"><rect width="1024" height="1024" rx="228"/></clipPath><g clip-path="url(#r)">{record(1200)}{LIGHT}{ARM}</g>')
    open(os.path.join(HERE, "../../../docs/.vuepress/public/images/needle.svg"), "w").write(site)
    for name, text in (("ios", ios), ("mac", mac)): open(os.path.join(HERE, name + ".svg"), "w").write(text)
    png(ios, os.path.join(APP, "ios.png"))
    for n in (16, 32, 64, 128, 256, 512, 1024): png(mac, os.path.join(APP, f"mac-{n}.png"), True, n)

def write(d, c):
    os.makedirs(d, exist_ok=True); json.dump({**c, "info": {"author": "xcode", "version": 1}}, open(os.path.join(d, "Contents.json"), "w"), indent=2)

def layer(path, w, h, base, tip, k, body, clear=False):
    f = w / base
    png(svg(w, h, f'<g transform="translate({(tip[0] - TIP[0] * k) * f} {(tip[1] - TIP[1] * k) * f}) scale({k * f})">{body}</g>'), path, clear)

def tv():
    brand = os.path.join(TV, "AppIcon.brandassets")
    write(TV, {})
    write(brand, {"assets": [
        {"filename": "Large.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"},
        {"filename": "Small.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"},
        {"filename": "Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"},
        {"filename": "Shelf.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"}]})
    for name, w, h, scales in (("Large", 1280, 768, (1,)), ("Small", 400, 240, (1, 2))):
        stack = os.path.join(brand, name + ".imagestack")
        write(stack, {"layers": [{"filename": "Front.imagestacklayer"}, {"filename": "Back.imagestacklayer"}]})
        for l in ("front", "back"):
            d = os.path.join(stack, l.title() + ".imagestacklayer"); write(d, {}); d = os.path.join(d, "Content.imageset")
            write(d, {"images": [{"filename": f"{l}-{s}x.png", "idiom": "tv", "scale": f"{s}x"} for s in scales]})
            for s in scales: layer(os.path.join(d, f"{l}-{s}x.png"), w * s, h * s, 1280, (540, 490), .74, ARM if l == "front" else record(2000), l == "front")
    for name, w in (("wide", 2320), ("shelf", 1920)):
        d = os.path.join(brand, name.title() + ".imageset")
        write(d, {"images": [{"filename": f"{name}-{s}x.png", "idiom": "tv", "scale": f"{s}x"} for s in (1, 2)]})
        for s in (1, 2): layer(os.path.join(d, f"{name}-{s}x.png"), w * s, 720 * s, w, (w * .5, 500), .9, record(2400) + ARM)

if __name__ == "__main__": apps(); tv()
