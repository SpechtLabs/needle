#!/usr/bin/env python3
"""Draws needle's icon for every device and the website, and the Apple TV's Top Shelf pictures.
   python3 App/Support/icon/draw.py [folder of needle-web-player's page]   (needs magick)

Specht Labs' woodpecker, and its beak is the needle. Four shapes: the cap, the face with the beak, the stripe on the
cheek, and the red patch at the back of the head. Black would vanish on the near-black behind dark and tinted icons, so
cap and stripe have another colour there. Tiny icons get a closer crop, a bigger eye and a beak of one colour."""
import json, os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TV = os.path.join(HERE, "../../TV/Assets.xcassets")
APP = os.path.join(HERE, "../../needle/Assets.xcassets/AppIcon.appiconset")
DOCS = os.path.join(HERE, "../../../docs/.vuepress/public")
INK, NEEDLE, PAPER, SHADE, RED = "#1b1a18", "#ff7a2f", "#fff3e2", "#e6d0b3", "#e0322b"
# The name as an outline (Archivo Narrow Bold, size 100, SIL Open Font License), so no font has to be there.
NEEDLE_TEXT = (268.9, "M6.0 0.0L6.0 -68.6L17.3 -68.6L38.5 -30.8Q39.1 -30.0 39.8 -28.5Q40.5 -26.9 41.1 -25.7Q41.6 -24.4 41.6 -24.4L41.9 -24.7Q41.9 -24.7 41.9 -25.9Q41.9 -27.1 41.9 -28.5Q41.8 -29.9 41.8 -30.4L41.8 -68.6L53.2 -68.6L53.2 0.0L41.8 0.0L20.6 -37.8Q20.2 -38.5 19.5 -40.1Q18.7 -41.6 18.1 -42.9Q17.5 -44.2 17.5 -44.2L17.1 -43.9Q17.1 -43.9 17.2 -42.9Q17.2 -41.8 17.2 -40.5Q17.3 -39.1 17.3 -38.2L17.3 0.0ZM82.9 1.2Q72.8 1.2 67.5 -5.5Q62.3 -12.1 62.3 -26.3Q62.3 -40.5 67.5 -47.2Q72.8 -53.8 82.5 -53.8Q92.0 -53.8 96.8 -47.2Q101.5 -40.5 101.5 -26.3L101.5 -23.3L74.8 -23.3Q74.9 -16.3 76.7 -12.5Q78.5 -8.6 82.9 -8.6Q86.0 -8.6 87.8 -11.2Q89.6 -13.9 89.6 -18.6L101.5 -18.6Q101.5 -8.5 96.2 -3.7Q90.9 1.2 82.9 1.2ZM74.9 -32.0L88.9 -32.0Q88.9 -37.7 87.4 -40.9Q85.8 -44.0 82.5 -44.0Q78.7 -44.0 77.0 -40.9Q75.2 -37.7 74.9 -32.0ZM128.5 1.2Q118.4 1.2 113.2 -5.5Q107.9 -12.1 107.9 -26.3Q107.9 -40.5 113.2 -47.2Q118.4 -53.8 128.1 -53.8Q137.6 -53.8 142.4 -47.2Q147.1 -40.5 147.1 -26.3L147.1 -23.3L120.4 -23.3Q120.5 -16.3 122.3 -12.5Q124.1 -8.6 128.5 -8.6Q131.6 -8.6 133.4 -11.2Q135.2 -13.9 135.2 -18.6L147.1 -18.6Q147.1 -8.5 141.8 -3.7Q136.5 1.2 128.5 1.2ZM120.5 -32.0L134.5 -32.0Q134.5 -37.7 133.0 -40.9Q131.4 -44.0 128.1 -44.0Q124.3 -44.0 122.6 -40.9Q120.8 -37.7 120.5 -32.0ZM171.4 1.2Q163.6 1.2 159.1 -5.5Q154.5 -12.1 154.5 -26.4Q154.5 -36.0 156.7 -42.1Q158.8 -48.1 162.5 -51.0Q166.2 -53.8 170.8 -53.8Q174.8 -53.8 178.0 -52.1Q181.1 -50.4 182.5 -47.2L183.0 -47.2L183.0 -72.3L195.0 -72.3L195.0 0.0L185.0 0.0L183.8 -6.5L183.3 -6.5Q181.4 -2.7 178.3 -0.8Q175.2 1.2 171.4 1.2ZM175.0 -9.7Q179.4 -9.7 181.2 -13.5Q183.0 -17.3 183.0 -24.4L183.0 -28.0Q183.0 -35.1 181.2 -39.0Q179.4 -42.9 175.0 -42.9Q170.7 -42.9 168.8 -39.1Q167.0 -35.3 167.0 -28.2L167.0 -24.4Q167.0 -17.3 168.8 -13.5Q170.7 -9.7 175.0 -9.7ZM205.9 0.0L205.9 -72.3L217.9 -72.3L217.9 0.0ZM247.0 1.2Q236.9 1.2 231.7 -5.5Q226.4 -12.1 226.4 -26.3Q226.4 -40.5 231.7 -47.2Q236.9 -53.8 246.6 -53.8Q256.1 -53.8 260.9 -47.2Q265.6 -40.5 265.6 -26.3L265.6 -23.3L238.9 -23.3Q239.0 -16.3 240.8 -12.5Q242.6 -8.6 247.0 -8.6Q250.1 -8.6 251.9 -11.2Q253.7 -13.9 253.7 -18.6L265.6 -18.6Q265.6 -8.5 260.3 -3.7Q255.0 1.2 247.0 1.2ZM239.0 -32.0L253.0 -32.0Q253.0 -37.7 251.5 -40.9Q249.9 -44.0 246.6 -44.0Q242.8 -44.0 241.1 -40.9Q239.3 -37.7 239.0 -32.0Z")

def bird(cap=INK, face=PAPER, shade=SHADE, patch=RED, eye=INK, tiny=False):
    """In a square of 1024. The neck goes on beyond its right edge."""
    place = "translate(-75 5) translate(40 984) scale(1.13) translate(-40 -984) " if tiny else ""
    return f'''<g transform="{place}translate(-20 20) rotate(-44 640 400)">
<path fill="{face}" d="M640 130C790 130 880 235 905 350C935 480 1010 560 1400 660L1400 1200L640 1200C650 900 650 760 570 650C480 635 412 560 404 440C395 260 490 130 640 130Z"/>
<path fill="{face}" d="M480 325L-90 450L480 545Z"/>{"" if tiny else f'<path fill="{shade}" d="M428 442L-90 450L480 545Z"/>'}
<path fill="{cap}" d="M404 385C408 225 500 112 645 112C800 112 892 225 914 348C937 480 1010 560 1400 660L1400 820C1020 770 850 640 800 480C770 385 720 330 640 325C540 318 470 345 404 385Z"/>
<path fill="{patch}" stroke="{patch}" stroke-width="8" d="M745 130C850 168 897 262 914 348C924 408 947 455 987 495C900 490 835 440 812 360C795 290 780 210 745 130Z"/>
<path {'transform="translate(40 75)" ' if tiny else ""}fill="{cap}" stroke="{cap}" stroke-width="18" stroke-linejoin="round" d="M418 505C520 522 615 545 690 622C760 695 800 800 810 1200L660 1200C660 900 640 760 560 660C480 640 430 590 418 505Z"/>
<circle cx="{556 if tiny else 572}" cy="415" r="{56 if tiny else 50}" fill="{eye}"/>{"" if tiny else f'<circle cx="556" cy="399" r="16" fill="{face}"/>'}</g>'''

GROUND = f'<rect x="-6000" y="-6000" width="12000" height="12000" fill="{NEEDLE}"/>'
NIGHT = '<linearGradient id="n" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#313131"/><stop offset="1" stop-color="#141414"/></linearGradient><rect width="1024" height="1024" fill="url(#n)"/>'
LIGHT = GROUND + bird()
DARK = bird(cap=NEEDLE)
TINTED = NIGHT + bird("#858585", "#ffffff", "#cfcfcf", "#bdbdbd", "#1c1c1c")

def svg(w, h, body): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">{body}</svg>'
def tile(body, inset=0, corner=228):
    """With round corners of its own, where nothing else rounds it."""
    side = 1024 - 2 * inset
    return svg(1024, 1024, f'<clipPath id="c"><rect x="{inset}" y="{inset}" width="{side}" height="{side}" rx="{corner}"/></clipPath><g clip-path="url(#c)"><g transform="translate({inset} {inset}) scale({side / 1024})">{body}</g></g>')
def png(text, path, clear=False, size=None):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as t: t.write(text)
    subprocess.run(["magick", "-background", "none" if clear else NEEDLE, t.name, *([] if clear else ["-alpha", "off"]), *(["-resize", f"{size}x{size}"] if size else []), "-strip", ("PNG32:" if clear else "PNG24:") + path], check=True)
    os.unlink(t.name)

SMALL = GROUND + bird(tiny=True)

def apps():
    for name, body in (("ios", LIGHT), ("ios-dark", DARK), ("ios-tinted", TINTED)): png(svg(1024, 1024, body), os.path.join(APP, name + ".png"), name == "ios-dark")
    for n in (16, 32, 64, 128, 256, 512, 1024): png(tile(SMALL if n < 64 else LIGHT, 100, 185), os.path.join(APP, f"mac-{n}.png"), True, n)
    open(os.path.join(DOCS, "images/needle.svg"), "w").write(tile(LIGHT))
    with tempfile.TemporaryDirectory() as d:
        sizes = [os.path.join(d, f"{n}.png") for n in (16, 32, 48)]
        for n, f in zip((16, 32, 48), sizes): png(tile(SMALL), f, True, n)
        subprocess.run(["magick", *sizes, os.path.join(DOCS, "favicon.ico")], check=True)

def web(folder):
    """The web player has the small one in the browser's tab and the large one on a Home Screen."""
    open(os.path.join(folder, "favicon.svg"), "w").write(tile(SMALL))
    open(os.path.join(folder, "icon.svg"), "w").write(tile(LIGHT))
    for n in (180, 512): png(svg(1024, 1024, LIGHT), os.path.join(folder, f"icon-{n}.png"), size=n)

def write(d, c):
    os.makedirs(d, exist_ok=True); json.dump({**c, "info": {"author": "xcode", "version": 1}}, open(os.path.join(d, "Contents.json"), "w"), indent=2)

def right(w, h, s, k, body):
    """The neck has to leave at the right edge, so the bird stands there, in the middle of the height."""
    return svg(w * s, h * s, f'<g transform="scale({s}) translate({w - 1024 * k} {h / 2 - 541 * k}) scale({k})">{body}</g>')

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
            for s in scales: png(right(w, h, s, .8 * h / 768, bird() if l == "front" else GROUND), os.path.join(d, f"{l}-{s}x.png"), l == "front")
    for name, w in (("wide", 2320), ("shelf", 1920)):
        d = os.path.join(brand, name.title() + ".imageset")
        write(d, {"images": [{"filename": f"{name}-{s}x.png", "idiom": "tv", "scale": f"{s}x"} for s in (1, 2)]})
        k = .76
        word = f'<path transform="translate({(200 - w + 1024 * k) / k} 640) scale({2.9 / k})" fill="{PAPER}" d="{NEEDLE_TEXT[1]}"/>'
        for s in (1, 2): png(right(w, 720, s, k, GROUND + word + bird()), os.path.join(d, f"{name}-{s}x.png"))

if __name__ == "__main__":
    apps(); tv()
    if len(sys.argv) > 1: web(sys.argv[1])
