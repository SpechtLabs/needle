#!/usr/bin/env python3
"""Draws needle's icon for every device and the website, and the Apple TV's Top Shelf pictures.
   python3 App/Support/icon/draw.py   (needs magick)

A record has one groove, not rings: it winds inwards while the record turns clockwise. Between two songs it runs
wider for one turn, and at the end it closes into a circle. The needle's tip sits in the groove, and the
paper label carries Specht Labs' woodpecker."""
import json, math, os, subprocess, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TV = os.path.join(HERE, "../../TV/Assets.xcassets")
APP = os.path.join(HERE, "../../needle/Assets.xcassets/AppIcon.appiconset")
DISC, INK, NEEDLE = "#1b1917", "#fff4e6", "#ff7a33"
CX, CY, TIP = 250, 850, (536, 608)
PITCH, GAP, SONG, INNER = 31, 62, 5, 196     # units a turn, units between songs, turns a song, where it ends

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

# The label's two lines as outlines (Archivo Narrow Bold, size 100, SIL Open Font License), so no font has to be there.
NEEDLE_TEXT = (268.9, "M6.0 0.0L6.0 -68.6L17.3 -68.6L38.5 -30.8Q39.1 -30.0 39.8 -28.5Q40.5 -26.9 41.1 -25.7Q41.6 -24.4 41.6 -24.4L41.9 -24.7Q41.9 -24.7 41.9 -25.9Q41.9 -27.1 41.9 -28.5Q41.8 -29.9 41.8 -30.4L41.8 -68.6L53.2 -68.6L53.2 0.0L41.8 0.0L20.6 -37.8Q20.2 -38.5 19.5 -40.1Q18.7 -41.6 18.1 -42.9Q17.5 -44.2 17.5 -44.2L17.1 -43.9Q17.1 -43.9 17.2 -42.9Q17.2 -41.8 17.2 -40.5Q17.3 -39.1 17.3 -38.2L17.3 0.0ZM82.9 1.2Q72.8 1.2 67.5 -5.5Q62.3 -12.1 62.3 -26.3Q62.3 -40.5 67.5 -47.2Q72.8 -53.8 82.5 -53.8Q92.0 -53.8 96.8 -47.2Q101.5 -40.5 101.5 -26.3L101.5 -23.3L74.8 -23.3Q74.9 -16.3 76.7 -12.5Q78.5 -8.6 82.9 -8.6Q86.0 -8.6 87.8 -11.2Q89.6 -13.9 89.6 -18.6L101.5 -18.6Q101.5 -8.5 96.2 -3.7Q90.9 1.2 82.9 1.2ZM74.9 -32.0L88.9 -32.0Q88.9 -37.7 87.4 -40.9Q85.8 -44.0 82.5 -44.0Q78.7 -44.0 77.0 -40.9Q75.2 -37.7 74.9 -32.0ZM128.5 1.2Q118.4 1.2 113.2 -5.5Q107.9 -12.1 107.9 -26.3Q107.9 -40.5 113.2 -47.2Q118.4 -53.8 128.1 -53.8Q137.6 -53.8 142.4 -47.2Q147.1 -40.5 147.1 -26.3L147.1 -23.3L120.4 -23.3Q120.5 -16.3 122.3 -12.5Q124.1 -8.6 128.5 -8.6Q131.6 -8.6 133.4 -11.2Q135.2 -13.9 135.2 -18.6L147.1 -18.6Q147.1 -8.5 141.8 -3.7Q136.5 1.2 128.5 1.2ZM120.5 -32.0L134.5 -32.0Q134.5 -37.7 133.0 -40.9Q131.4 -44.0 128.1 -44.0Q124.3 -44.0 122.6 -40.9Q120.8 -37.7 120.5 -32.0ZM171.4 1.2Q163.6 1.2 159.1 -5.5Q154.5 -12.1 154.5 -26.4Q154.5 -36.0 156.7 -42.1Q158.8 -48.1 162.5 -51.0Q166.2 -53.8 170.8 -53.8Q174.8 -53.8 178.0 -52.1Q181.1 -50.4 182.5 -47.2L183.0 -47.2L183.0 -72.3L195.0 -72.3L195.0 0.0L185.0 0.0L183.8 -6.5L183.3 -6.5Q181.4 -2.7 178.3 -0.8Q175.2 1.2 171.4 1.2ZM175.0 -9.7Q179.4 -9.7 181.2 -13.5Q183.0 -17.3 183.0 -24.4L183.0 -28.0Q183.0 -35.1 181.2 -39.0Q179.4 -42.9 175.0 -42.9Q170.7 -42.9 168.8 -39.1Q167.0 -35.3 167.0 -28.2L167.0 -24.4Q167.0 -17.3 168.8 -13.5Q170.7 -9.7 175.0 -9.7ZM205.9 0.0L205.9 -72.3L217.9 -72.3L217.9 0.0ZM247.0 1.2Q236.9 1.2 231.7 -5.5Q226.4 -12.1 226.4 -26.3Q226.4 -40.5 231.7 -47.2Q236.9 -53.8 246.6 -53.8Q256.1 -53.8 260.9 -47.2Q265.6 -40.5 265.6 -26.3L265.6 -23.3L238.9 -23.3Q239.0 -16.3 240.8 -12.5Q242.6 -8.6 247.0 -8.6Q250.1 -8.6 251.9 -11.2Q253.7 -13.9 253.7 -18.6L265.6 -18.6Q265.6 -8.5 260.3 -3.7Q255.0 1.2 247.0 1.2ZM239.0 -32.0L253.0 -32.0Q253.0 -37.7 251.5 -40.9Q249.9 -44.0 246.6 -44.0Q242.8 -44.0 241.1 -40.9Q239.3 -37.7 239.0 -32.0Z")
LABS_TEXT = (527.6, "M26.7 1.2Q20.4 1.2 15.0 -1.2Q9.6 -3.6 6.3 -8.3Q3.0 -13.1 3.0 -20.1Q3.0 -20.7 3.1 -21.3Q3.1 -21.9 3.1 -22.3L16.4 -22.3Q16.4 -22.2 16.4 -21.7Q16.3 -21.1 16.3 -20.7Q16.3 -15.8 19.2 -12.8Q22.1 -9.8 27.3 -9.8Q33.1 -9.8 35.4 -12.4Q37.7 -14.9 37.7 -17.9Q37.7 -21.4 35.9 -23.5Q34.1 -25.6 31.2 -27.0Q28.2 -28.3 24.7 -29.4Q21.1 -30.5 17.5 -31.9Q13.9 -33.3 11.0 -35.6Q8.0 -37.8 6.2 -41.4Q4.4 -45.0 4.4 -50.6Q4.4 -57.1 7.6 -61.4Q10.8 -65.6 16.1 -67.7Q21.3 -69.8 27.4 -69.8Q33.4 -69.8 38.5 -67.7Q43.5 -65.6 46.6 -61.2Q49.6 -56.7 49.6 -49.6L49.6 -48.4L36.5 -48.4L36.5 -49.3Q36.5 -53.7 34.1 -56.2Q31.6 -58.8 27.2 -58.8Q22.6 -58.8 20.1 -56.8Q17.6 -54.7 17.6 -51.5Q17.6 -48.5 19.4 -46.7Q21.2 -44.9 24.2 -43.7Q27.1 -42.5 30.7 -41.5Q34.3 -40.4 37.9 -39.0Q41.4 -37.6 44.4 -35.4Q47.3 -33.1 49.1 -29.6Q50.9 -26.0 50.9 -20.6Q50.9 -12.7 47.8 -8.0Q44.7 -3.2 39.2 -1.0Q33.8 1.2 26.7 1.2ZM64.2 17.3L64.2 -52.6L74.2 -52.6L75.4 -46.1L75.9 -46.1Q77.9 -49.9 81.0 -51.9Q84.1 -53.8 87.8 -53.8Q95.6 -53.8 100.2 -47.2Q104.7 -40.5 104.7 -26.2Q104.7 -16.7 102.6 -10.6Q100.4 -4.5 96.8 -1.7Q93.1 1.2 88.4 1.2Q84.4 1.2 81.2 -0.6Q78.1 -2.3 76.7 -5.4L76.2 -5.4L76.2 17.3ZM84.2 -9.7Q88.6 -9.7 90.4 -13.5Q92.2 -17.3 92.2 -24.4L92.2 -28.2Q92.2 -35.3 90.4 -39.1Q88.6 -42.9 84.2 -42.9Q79.9 -42.9 78.1 -39.1Q76.2 -35.3 76.2 -28.2L76.2 -24.6Q76.2 -17.5 78.1 -13.6Q79.9 -9.7 84.2 -9.7ZM136.5 1.2Q126.4 1.2 121.2 -5.5Q115.9 -12.1 115.9 -26.3Q115.9 -40.5 121.2 -47.2Q126.4 -53.8 136.1 -53.8Q145.6 -53.8 150.4 -47.2Q155.1 -40.5 155.1 -26.3L155.1 -23.3L128.4 -23.3Q128.5 -16.3 130.3 -12.5Q132.1 -8.6 136.5 -8.6Q139.6 -8.6 141.4 -11.2Q143.2 -13.9 143.2 -18.6L155.1 -18.6Q155.1 -8.5 149.8 -3.7Q144.5 1.2 136.5 1.2ZM128.5 -32.0L142.5 -32.0Q142.5 -37.7 141.0 -40.9Q139.4 -44.0 136.1 -44.0Q132.3 -44.0 130.6 -40.9Q128.8 -37.7 128.5 -32.0ZM186.4 1.2Q176.1 1.2 171.3 -5.5Q166.5 -12.1 166.5 -26.3Q166.5 -40.5 171.4 -47.2Q176.3 -53.8 186.0 -53.8Q194.4 -53.8 199.4 -48.8Q204.4 -43.8 204.4 -32.8L192.1 -32.8Q192.1 -38.4 190.6 -41.1Q189.1 -43.7 186.0 -43.7Q182.2 -43.7 180.6 -39.8Q179.0 -35.8 179.0 -28.2L179.0 -24.4Q179.0 -16.8 180.7 -12.9Q182.4 -8.9 186.4 -8.9Q189.6 -8.9 191.1 -11.7Q192.5 -14.4 192.5 -19.8L204.4 -19.8Q204.4 -12.5 202.2 -7.9Q200.0 -3.2 196.0 -1.0Q191.9 1.2 186.4 1.2ZM217.5 0.0L217.5 -72.3L229.5 -72.3L229.5 -47.0L229.9 -47.0Q231.6 -49.5 234.8 -51.7Q238.0 -53.8 242.6 -53.8Q248.7 -53.8 252.7 -50.0Q256.6 -46.2 256.6 -36.9L256.6 0.0L244.6 0.0L244.6 -33.6Q244.6 -38.7 242.8 -40.8Q240.9 -42.9 237.7 -42.9Q234.2 -42.9 231.8 -39.9Q229.5 -36.8 229.5 -32.4L229.5 0.0ZM284.7 1.2Q279.9 1.2 277.2 -0.9Q274.5 -2.9 273.4 -6.2Q272.3 -9.4 272.3 -12.9L272.3 -42.5L267.0 -42.5L267.0 -52.6L272.3 -52.6L274.1 -67.4L284.3 -67.4L284.3 -52.6L291.9 -52.6L291.9 -42.5L284.3 -42.5L284.3 -13.2Q284.3 -8.9 288.5 -8.9L291.9 -8.9L291.9 0.0Q290.6 0.4 288.5 0.8Q286.4 1.2 284.7 1.2ZM330.2 0.0L330.2 -68.6L343.0 -68.6L343.0 -12.0L372.0 -12.0L372.0 0.0ZM392.9 1.2Q391.1 1.2 388.8 0.6Q386.5 0.0 384.5 -1.6Q382.4 -3.2 381.1 -6.1Q379.7 -9.0 379.7 -13.6Q379.7 -20.7 383.1 -24.7Q386.4 -28.7 392.3 -30.4Q398.2 -32.0 405.8 -32.0L405.8 -37.5Q405.8 -40.2 404.8 -42.1Q403.8 -44.0 400.3 -44.0Q396.6 -44.0 395.3 -42.2Q394.0 -40.4 394.0 -38.5L394.0 -37.0L382.3 -37.0Q382.2 -37.5 382.2 -38.0Q382.2 -38.5 382.2 -39.2Q382.2 -45.8 387.1 -49.8Q391.9 -53.8 400.0 -53.8Q409.2 -53.8 413.6 -49.8Q417.9 -45.7 417.9 -38.3L417.9 -12.4Q417.9 -10.5 418.8 -9.7Q419.7 -8.9 420.7 -8.9L423.1 -8.9L423.1 -0.4Q422.1 0.1 420.4 0.7Q418.7 1.2 416.0 1.2Q412.4 1.2 410.0 -0.7Q407.6 -2.6 406.7 -5.7L406.2 -5.7Q404.0 -2.6 401.1 -0.7Q398.2 1.2 392.9 1.2ZM397.9 -8.8Q400.8 -8.8 402.5 -10.4Q404.2 -12.0 405.0 -14.6Q405.8 -17.2 405.8 -20.3L405.8 -23.3Q402.3 -23.3 399.2 -22.6Q396.0 -21.8 394.0 -20.0Q392.0 -18.1 392.0 -14.7Q392.0 -12.0 393.4 -10.4Q394.8 -8.8 397.9 -8.8ZM457.0 1.2Q453.3 1.2 450.2 -0.8Q447.1 -2.7 445.1 -6.5L444.6 -6.5L443.4 0.0L433.4 0.0L433.4 -72.3L445.4 -72.3L445.4 -47.2L445.9 -47.2Q447.3 -50.4 450.5 -52.1Q453.6 -53.8 457.6 -53.8Q462.3 -53.8 466.0 -51.0Q469.6 -48.1 471.8 -42.1Q473.9 -36.0 473.9 -26.4Q473.9 -12.1 469.4 -5.5Q464.8 1.2 457.0 1.2ZM453.4 -9.7Q457.8 -9.7 459.6 -13.5Q461.4 -17.3 461.4 -24.4L461.4 -28.2Q461.4 -35.3 459.6 -39.1Q457.8 -42.9 453.4 -42.9Q449.1 -42.9 447.3 -39.0Q445.4 -35.1 445.4 -28.0L445.4 -24.4Q445.4 -17.3 447.3 -13.5Q449.1 -9.7 453.4 -9.7ZM504.4 1.2Q498.4 1.2 494.1 -0.9Q489.8 -3.0 487.6 -6.8Q485.3 -10.5 485.3 -15.5Q485.3 -15.9 485.4 -16.3Q485.4 -16.7 485.4 -16.7L497.6 -16.7L497.6 -16.0Q497.7 -11.8 500.0 -10.2Q502.3 -8.6 504.8 -8.6Q507.2 -8.6 509.5 -9.9Q511.8 -11.1 511.8 -14.3Q511.8 -17.1 510.0 -18.6Q508.1 -20.0 505.2 -20.9Q502.2 -21.7 499.0 -22.6Q495.7 -23.5 492.8 -25.2Q489.8 -26.8 488.0 -29.8Q486.1 -32.7 486.1 -37.8Q486.1 -43.2 488.6 -46.8Q491.1 -50.3 495.4 -52.1Q499.7 -53.8 504.9 -53.8Q509.9 -53.8 514.0 -52.1Q518.0 -50.4 520.4 -47.2Q522.7 -44.0 522.7 -39.5Q522.7 -38.7 522.7 -38.0Q522.6 -37.3 522.6 -37.2L510.4 -37.2L510.4 -37.4Q510.3 -40.9 508.8 -42.5Q507.2 -44.0 504.5 -44.0Q502.7 -44.0 501.3 -43.4Q499.9 -42.7 499.1 -41.6Q498.3 -40.4 498.3 -38.8Q498.3 -36.3 500.2 -35.0Q502.0 -33.7 505.0 -32.9Q507.9 -32.1 511.2 -31.2Q514.4 -30.4 517.4 -28.8Q520.3 -27.1 522.2 -24.1Q524.0 -21.0 524.0 -15.8Q524.0 -9.4 521.5 -5.7Q518.9 -2.0 514.5 -0.4Q510.0 1.2 504.4 1.2Z")
LABEL, PAPER, PRINT = 172, "#0b8388", "#fff4e6"

def line(text, y, size, color):
    width, d = text
    return f'<path transform="translate({CX - width * size / 200:.1f} {CY + y}) scale({size / 100})" fill="{color}" d="{d}"/>'

def label(plain=False):
    """The paper in the middle, with Specht Labs' woodpecker, two lines and the hole. Tiny icons get it without print."""
    out = f'<circle cx="{CX}" cy="{CY}" r="{LABEL}" fill="{PAPER}"/>'
    if not plain:
        bird = open(os.path.join(HERE, "woodpecker.svg")).read().split(">", 1)[1].rsplit("</svg>", 1)[0]
        out += f'<circle cx="{CX}" cy="{CY}" r="{LABEL - 10}" fill="none" stroke="{PRINT}" stroke-opacity=".35" stroke-width="2.5"/>'
        out += f'<g transform="translate({CX - 72} {CY - 160}) scale(.72)">{bird}</g>'
        out += line(NEEDLE_TEXT, 82, 74, PRINT) + line(LABS_TEXT, 118, 31, PRINT)
    return out + f'<circle cx="{CX}" cy="{CY}" r="{22 if plain else 13}" fill="{DISC}"/>'

def record(outer, plain=False): return f'<rect x="-6000" y="-6000" width="12000" height="12000" fill="{DISC}"/>' + groove(outer) + label(plain)
LIGHT = '<path d="M250 850L770 -390L1130 -160Z" fill="url(#l)"/>'
ARM = f'<path d="M1264 -367L1382 -249L604 548L540 612L532 604L586 532Z" fill="{NEEDLE}"/><circle cx="{TIP[0]}" cy="{TIP[1]}" r="15" fill="{INK}"/>'
DEFS = f'<defs><linearGradient id="l" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="{INK}" stop-opacity="0"/><stop offset="1" stop-color="{INK}" stop-opacity=".16"/></linearGradient><clipPath id="c"><rect x="100" y="100" width="824" height="824" rx="185"/></clipPath></defs>'

def svg(w, h, body): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">{DEFS}{body}</svg>'
def png(text, path, clear=False, size=None):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as t: t.write(text)
    subprocess.run(["magick", "-background", "none" if clear else DISC, t.name, *([] if clear else ["-alpha", "off"]), *(["-resize", f"{size}x{size}"] if size else []), "-strip", ("PNG32:" if clear else "PNG24:") + path], check=True)
    os.unlink(t.name)

def apps():
    def tile(plain): return svg(1024, 1024, f'<g clip-path="url(#c)"><g transform="translate(100 100) scale(.8047)">{record(1200, plain)}{LIGHT}{ARM}</g></g>')
    ios, mac = svg(1024, 1024, record(1200) + LIGHT + ARM), tile(False)
    site = svg(1024, 1024, f'<clipPath id="r"><rect width="1024" height="1024" rx="228"/></clipPath><g clip-path="url(#r)">{record(1200)}{LIGHT}{ARM}</g>')
    open(os.path.join(HERE, "../../../docs/.vuepress/public/images/needle.svg"), "w").write(site)
    for name, text in (("ios", ios), ("mac", mac)): open(os.path.join(HERE, name + ".svg"), "w").write(text)
    png(ios, os.path.join(APP, "ios.png"))
    for n in (16, 32, 64, 128, 256, 512, 1024): png(tile(n < 64), os.path.join(APP, f"mac-{n}.png"), True, n)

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
            for s in scales: layer(os.path.join(d, f"{l}-{s}x.png"), w * s, h * s, 1280, (540, 440), .66, ARM if l == "front" else record(2000), l == "front")
    for name, w in (("wide", 2320), ("shelf", 1920)):
        d = os.path.join(brand, name.title() + ".imageset")
        write(d, {"images": [{"filename": f"{name}-{s}x.png", "idiom": "tv", "scale": f"{s}x"} for s in (1, 2)]})
        for s in (1, 2): layer(os.path.join(d, f"{name}-{s}x.png"), w * s, 720 * s, w, (w * .5, 320), .9, record(2400) + ARM)

if __name__ == "__main__": apps(); tv()
