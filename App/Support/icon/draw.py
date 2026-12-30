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
# The middle of the record is the middle of the icon's round corner, so the label keeps the same distance all around.
CX, CY, TIP = 228, 796, (536, 608)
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
LABS_TEXT = (491.8, "M26.7 1.2Q20.4 1.2 15.0 -1.2Q9.6 -3.6 6.3 -8.3Q3.0 -13.1 3.0 -20.1Q3.0 -20.7 3.1 -21.3Q3.1 -21.9 3.1 -22.3L16.4 -22.3Q16.4 -22.2 16.4 -21.7Q16.3 -21.1 16.3 -20.7Q16.3 -15.8 19.2 -12.8Q22.1 -9.8 27.3 -9.8Q33.1 -9.8 35.4 -12.4Q37.7 -14.9 37.7 -17.9Q37.7 -21.4 35.9 -23.5Q34.1 -25.6 31.2 -27.0Q28.2 -28.3 24.7 -29.4Q21.1 -30.5 17.5 -31.9Q13.9 -33.3 11.0 -35.6Q8.0 -37.8 6.2 -41.4Q4.4 -45.0 4.4 -50.6Q4.4 -57.1 7.6 -61.4Q10.8 -65.6 16.1 -67.7Q21.3 -69.8 27.4 -69.8Q33.4 -69.8 38.5 -67.7Q43.5 -65.6 46.6 -61.2Q49.6 -56.7 49.6 -49.6L49.6 -48.4L36.5 -48.4L36.5 -49.3Q36.5 -53.7 34.1 -56.2Q31.6 -58.8 27.2 -58.8Q22.6 -58.8 20.1 -56.8Q17.6 -54.7 17.6 -51.5Q17.6 -48.5 19.4 -46.7Q21.2 -44.9 24.2 -43.7Q27.1 -42.5 30.7 -41.5Q34.3 -40.4 37.9 -39.0Q41.4 -37.6 44.4 -35.4Q47.3 -33.1 49.1 -29.6Q50.9 -26.0 50.9 -20.6Q50.9 -12.7 47.8 -8.0Q44.7 -3.2 39.2 -1.0Q33.8 1.2 26.7 1.2ZM63.2 17.3L63.2 -52.6L73.2 -52.6L74.4 -46.1L74.9 -46.1Q76.9 -49.9 80.0 -51.9Q83.1 -53.8 86.8 -53.8Q94.6 -53.8 99.2 -47.2Q103.7 -40.5 103.7 -26.2Q103.7 -16.7 101.6 -10.6Q99.4 -4.5 95.8 -1.7Q92.1 1.2 87.4 1.2Q83.4 1.2 80.2 -0.6Q77.1 -2.3 75.7 -5.4L75.2 -5.4L75.2 17.3ZM83.2 -9.7Q87.6 -9.7 89.4 -13.5Q91.2 -17.3 91.2 -24.4L91.2 -28.2Q91.2 -35.3 89.4 -39.1Q87.6 -42.9 83.2 -42.9Q78.9 -42.9 77.1 -39.1Q75.2 -35.3 75.2 -28.2L75.2 -24.6Q75.2 -17.5 77.1 -13.6Q78.9 -9.7 83.2 -9.7ZM134.5 1.2Q124.4 1.2 119.2 -5.5Q113.9 -12.1 113.9 -26.3Q113.9 -40.5 119.2 -47.2Q124.4 -53.8 134.1 -53.8Q143.6 -53.8 148.4 -47.2Q153.1 -40.5 153.1 -26.3L153.1 -23.3L126.4 -23.3Q126.5 -16.3 128.3 -12.5Q130.1 -8.6 134.5 -8.6Q137.6 -8.6 139.4 -11.2Q141.2 -13.9 141.2 -18.6L153.1 -18.6Q153.1 -8.5 147.8 -3.7Q142.5 1.2 134.5 1.2ZM126.5 -32.0L140.5 -32.0Q140.5 -37.7 139.0 -40.9Q137.4 -44.0 134.1 -44.0Q130.3 -44.0 128.6 -40.9Q126.8 -37.7 126.5 -32.0ZM183.4 1.2Q173.1 1.2 168.3 -5.5Q163.5 -12.1 163.5 -26.3Q163.5 -40.5 168.4 -47.2Q173.3 -53.8 183.0 -53.8Q191.4 -53.8 196.4 -48.8Q201.4 -43.8 201.4 -32.8L189.1 -32.8Q189.1 -38.4 187.6 -41.1Q186.1 -43.7 183.0 -43.7Q179.2 -43.7 177.6 -39.8Q176.0 -35.8 176.0 -28.2L176.0 -24.4Q176.0 -16.8 177.7 -12.9Q179.4 -8.9 183.4 -8.9Q186.6 -8.9 188.1 -11.7Q189.5 -14.4 189.5 -19.8L201.4 -19.8Q201.4 -12.5 199.2 -7.9Q197.0 -3.2 193.0 -1.0Q188.9 1.2 183.4 1.2ZM213.5 0.0L213.5 -72.3L225.5 -72.3L225.5 -47.0L225.9 -47.0Q227.6 -49.5 230.8 -51.7Q234.0 -53.8 238.6 -53.8Q244.7 -53.8 248.7 -50.0Q252.6 -46.2 252.6 -36.9L252.6 0.0L240.6 0.0L240.6 -33.6Q240.6 -38.7 238.8 -40.8Q236.9 -42.9 233.7 -42.9Q230.2 -42.9 227.8 -39.9Q225.5 -36.8 225.5 -32.4L225.5 0.0ZM279.7 1.2Q274.9 1.2 272.2 -0.9Q269.5 -2.9 268.4 -6.2Q267.3 -9.4 267.3 -12.9L267.3 -42.5L262.0 -42.5L262.0 -52.6L267.3 -52.6L269.1 -67.4L279.3 -67.4L279.3 -52.6L286.9 -52.6L286.9 -42.5L279.3 -42.5L279.3 -13.2Q279.3 -8.9 283.5 -8.9L286.9 -8.9L286.9 0.0Q285.6 0.4 283.5 0.8Q281.4 1.2 279.7 1.2ZM297.4 0.0L297.4 -68.6L310.2 -68.6L310.2 -12.0L339.2 -12.0L339.2 0.0ZM359.1 1.2Q357.3 1.2 355.0 0.6Q352.7 0.0 350.7 -1.6Q348.6 -3.2 347.3 -6.1Q345.9 -9.0 345.9 -13.6Q345.9 -20.7 349.3 -24.7Q352.6 -28.7 358.5 -30.4Q364.4 -32.0 372.0 -32.0L372.0 -37.5Q372.0 -40.2 371.0 -42.1Q370.0 -44.0 366.5 -44.0Q362.8 -44.0 361.5 -42.2Q360.2 -40.4 360.2 -38.5L360.2 -37.0L348.5 -37.0Q348.4 -37.5 348.4 -38.0Q348.4 -38.5 348.4 -39.2Q348.4 -45.8 353.3 -49.8Q358.1 -53.8 366.2 -53.8Q375.4 -53.8 379.8 -49.8Q384.1 -45.7 384.1 -38.3L384.1 -12.4Q384.1 -10.5 385.0 -9.7Q385.9 -8.9 386.9 -8.9L389.3 -8.9L389.3 -0.4Q388.3 0.1 386.6 0.7Q384.9 1.2 382.2 1.2Q378.6 1.2 376.2 -0.7Q373.8 -2.6 372.9 -5.7L372.4 -5.7Q370.2 -2.6 367.3 -0.7Q364.4 1.2 359.1 1.2ZM364.1 -8.8Q367.0 -8.8 368.7 -10.4Q370.4 -12.0 371.2 -14.6Q372.0 -17.2 372.0 -20.3L372.0 -23.3Q368.5 -23.3 365.4 -22.6Q362.2 -21.8 360.2 -20.0Q358.2 -18.1 358.2 -14.7Q358.2 -12.0 359.6 -10.4Q361.0 -8.8 364.1 -8.8ZM422.2 1.2Q418.5 1.2 415.4 -0.8Q412.3 -2.7 410.3 -6.5L409.8 -6.5L408.6 0.0L398.6 0.0L398.6 -72.3L410.6 -72.3L410.6 -47.2L411.1 -47.2Q412.5 -50.4 415.7 -52.1Q418.8 -53.8 422.8 -53.8Q427.5 -53.8 431.2 -51.0Q434.8 -48.1 437.0 -42.1Q439.1 -36.0 439.1 -26.4Q439.1 -12.1 434.6 -5.5Q430.0 1.2 422.2 1.2ZM418.6 -9.7Q423.0 -9.7 424.8 -13.5Q426.6 -17.3 426.6 -24.4L426.6 -28.2Q426.6 -35.3 424.8 -39.1Q423.0 -42.9 418.6 -42.9Q414.3 -42.9 412.5 -39.0Q410.6 -35.1 410.6 -28.0L410.6 -24.4Q410.6 -17.3 412.5 -13.5Q414.3 -9.7 418.6 -9.7ZM468.6 1.2Q462.6 1.2 458.3 -0.9Q454.0 -3.0 451.8 -6.8Q449.5 -10.5 449.5 -15.5Q449.5 -15.9 449.6 -16.3Q449.6 -16.7 449.6 -16.7L461.8 -16.7L461.8 -16.0Q461.9 -11.8 464.2 -10.2Q466.5 -8.6 469.0 -8.6Q471.4 -8.6 473.7 -9.9Q476.0 -11.1 476.0 -14.3Q476.0 -17.1 474.2 -18.6Q472.3 -20.0 469.4 -20.9Q466.4 -21.7 463.2 -22.6Q459.9 -23.5 457.0 -25.2Q454.0 -26.8 452.2 -29.8Q450.3 -32.7 450.3 -37.8Q450.3 -43.2 452.8 -46.8Q455.3 -50.3 459.6 -52.1Q463.9 -53.8 469.1 -53.8Q474.1 -53.8 478.2 -52.1Q482.2 -50.4 484.6 -47.2Q486.9 -44.0 486.9 -39.5Q486.9 -38.7 486.9 -38.0Q486.8 -37.3 486.8 -37.2L474.6 -37.2L474.6 -37.4Q474.5 -40.9 473.0 -42.5Q471.4 -44.0 468.7 -44.0Q466.9 -44.0 465.5 -43.4Q464.1 -42.7 463.3 -41.6Q462.5 -40.4 462.5 -38.8Q462.5 -36.3 464.4 -35.0Q466.2 -33.7 469.2 -32.9Q472.1 -32.1 475.4 -31.2Q478.6 -30.4 481.6 -28.8Q484.5 -27.1 486.4 -24.1Q488.2 -21.0 488.2 -15.8Q488.2 -9.4 485.7 -5.7Q483.1 -2.0 478.7 -0.4Q474.2 1.2 468.6 1.2Z")
LABEL, PAPER, PRINT = 172, "#0b8388", "#fff4e6"

def line(text, y, size, color):
    width, d = text
    return f'<path transform="translate({CX - width * size / 200:.1f} {CY + y}) scale({size / 100})" fill="{color}" d="{d}"/>'

def label(plain=False):
    """The paper in the middle, with two lines, the hole and Specht Labs' woodpecker beside it. Tiny icons get it without print."""
    out = f'<circle cx="{CX}" cy="{CY}" r="{LABEL}" fill="{PAPER}"/>'
    if not plain:
        bird = open(os.path.join(HERE, "woodpecker.svg")).read().split(">", 1)[1].rsplit("</svg>", 1)[0]
        out += f'<circle cx="{CX}" cy="{CY}" r="{LABEL - 10}" fill="none" stroke="{PRINT}" stroke-opacity=".35" stroke-width="2.5"/>'
        out += f'<g transform="translate({CX + 5} {CY - 69}) scale(.75)">{bird}</g>'
        out += line(NEEDLE_TEXT, -66, 70, PRINT) + line(LABS_TEXT, 111, 43, PRINT)
    return out + f'<circle cx="{CX}" cy="{CY}" r="{22 if plain else 13}" fill="{DISC}"/>'

def record(outer, plain=False): return f'<rect x="-6000" y="-6000" width="12000" height="12000" fill="{DISC}"/>' + groove(outer) + label(plain)
LIGHT = f'<path d="M{CX} {CY}L770 -390L1130 -160Z" fill="url(#l)"/>'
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
            for s in scales: layer(os.path.join(d, f"{l}-{s}x.png"), w * s, h * s, 1280, (448, 416), .8, ARM if l == "front" else record(2000), l == "front")
    for name, w in (("wide", 2320), ("shelf", 1920)):
        d = os.path.join(brand, name.title() + ".imageset")
        write(d, {"images": [{"filename": f"{name}-{s}x.png", "idiom": "tv", "scale": f"{s}x"} for s in (1, 2)]})
        for s in (1, 2): layer(os.path.join(d, f"{name}-{s}x.png"), w * s, 720 * s, w, (w * .5, 320), .9, record(2400) + ARM)

if __name__ == "__main__": apps(); tv()
