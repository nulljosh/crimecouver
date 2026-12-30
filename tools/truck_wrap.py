"""Paints the wrap on Dad's pickup after the real one (bcgd/shop/marketing/site/truck-from-garage.jpg): matte grey cab, green
canopy and bed with the garage door monster, a film strip down the back door, the badge on the front door. Drawn, not
photographed, and the phone number stays out.
Run: uvx --with pillow --with numpy python tools/truck_wrap.py [preview.jpg]  -> tools/truck_wrap.webp, which tools/truck.py puts on truck.glb"""
import math, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
ROOT = Path(__file__).resolve().parent.parent; HEAVY = str(ROOT / 'godot/assets/Seawall.ttf'); LIB = '/System/Library/Fonts/Supplemental/'; SERIF = LIB + 'Times New Roman Bold.ttf'; SLANT = LIB + 'Georgia Bold Italic.ttf'
INK = (24, 27, 28); GREY = (112, 114, 117); DEEP = (38, 46, 44); YELLOW = (244, 226, 128); WHITE = (240, 240, 236)
S = 2; PX = 2048 * S / 5.42; TOP = 1.86; W, H = 2048 * S, int(1.46 * 2048 / 5.42) * S  # metres from the tail, metres off the road

def strip(z): return 1.95 + .55 * (max(0, 1.42 - z) / .84) ** 1.25  # the film strip's middle: down the back pillar, then forward across the door

def truck(nose_right):
    im = Image.new('RGBA', (W, H), (*GREY, 255)); X = (lambda m: m * PX) if nose_right else (lambda m: W - m * PX)
    P = lambda pts: [(X(x), (TOP - z) * PX) for x, z in pts]
    zs = [.40 + 1.46 * i / 60 for i in range(61)]
    # the green: mint at the roof, olive at the sill, with faint tools all over it
    t = np.linspace(0, 1, H)[:, None, None]; g = np.array([[[126, 200, 150]]]) * (1 - t) + np.array([[[136, 164, 96]]]) * t; green = Image.fromarray(np.broadcast_to(g, (H, W, 3)).astype('u1')).convert('RGBA'); tools = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(tools); r = random.Random(4)
    for i in range(90):
        x, z, a, n = r.uniform(0, 2.6), r.uniform(.4, 1.86), r.uniform(0, 6.3), r.uniform(.05, .09); q = lambda u, v: (x + u * math.cos(a) - v * math.sin(a), z + u * math.sin(a) + v * math.cos(a)); c = (60, 96, 60, 62)
        d.line(P([q(-n, 0), q(n, 0)]), fill=c, width=int(.018 * PX))
        if i % 2: d.line(P([q(n, -.03), q(n, .03)]), fill=c, width=int(.03 * PX))
        else: d.arc([*(v - .028 * PX for v in P([q(n, 0)])[0]), *(v + .028 * PX for v in P([q(n, 0)])[0])], 40, 320, fill=c, width=int(.014 * PX))
    green.alpha_composite(tools); mask = Image.new('L', (W, H), 0); ImageDraw.Draw(mask).polygon(P([(0, .40)] + [(strip(z), z) for z in zs] + [(0, 1.86)]), fill=255); im.paste(green, (0, 0), mask)
    d = ImageDraw.Draw(im)
    poly = lambda pts, fill, line=0: d.polygon(P(pts), fill=fill, outline=INK if line else None, width=line or 1)
    ink = lambda pts, w=.012, fill=INK: d.line(P(pts), fill=fill, width=int(w * PX), joint='curve')
    def text(t, x, z, wide, fill, font=HEAVY, edge=0):
        f = ImageFont.truetype(font, 200); b = f.getbbox(t, stroke_width=edge); g = Image.new('RGBA', (b[2] - b[0] + 20, b[3] - b[1] + 20)); ImageDraw.Draw(g).text((10 - b[0], 10 - b[1]), t, font=f, fill=fill, stroke_width=edge, stroke_fill=INK)
        g = g.resize((int(wide * PX), int(g.height * wide * PX / g.width)), Image.LANCZOS); im.alpha_composite(g, (max(0, int(X(x) - g.width / 2)), max(0, int((TOP - z) * PX - g.height / 2))))
    # the monster: a garage from the roof to the wheel, its door a sly face
    for k in range(4): poly([(.98 + k * .15, 1.62), (.99 + k * .15, 1.72), (1.11 + k * .15, 1.70), (1.10 + k * .15, 1.60)], (92, 140, 112))
    poly([(.45, .84), (.53, 1.62), (.55, 1.77), (.66, 1.77), (.61, .98), (1.42, .96), (1.45, 1.55), (.62, 1.62), (.64, 1.775), (1.57, 1.70), (1.56, .80), (1.46, .76), (1.42, .90)], DEEP)
    poly([(.45, .84), (.47, 1.00), (1.50, .97), (1.50, .80)], DEEP)
    for k in range(9): x = .485 + k * .112; poly([(x, .965 - k * .003), (x + .108, .963 - k * .003), (x + .054, .84)], (150, 186, 118))
    for cx, s in ((.83, 1), (1.18, -1)):  # half-shut eyes
        low = [(cx + .155 * math.cos(a), 1.355 + .165 * math.sin(a)) for a in [math.pi + math.pi * i / 16 for i in range(17)]]; lid = [(cx + s * .155, 1.352), (cx, 1.40), (cx - s * .155, 1.475)]; lid = lid if s > 0 else lid[::-1]
        shape = low + lid; poly(shape, (134, 196, 146)); poly([(cx - .125, 1.345), (cx - .06, 1.375), (cx + .06, 1.375), (cx + .125, 1.345), (cx + .085, 1.262), (cx - .085, 1.262)], INK); ink(shape + shape[:2], .014)
        ink([(cx - s * .150, 1.50), (cx - s * .08, 1.425), (cx - s * .05, 1.455), (cx + s * .02, 1.392), (cx + s * .05, 1.415), (cx + s * .15, 1.350)], .022)
    for x in (.985, 1.030): ink([(x, 1.49), (x + .006, 1.41)], .008)
    ink([(.86, 1.165), (.885, 1.135), (.92, 1.145), (.96, 1.105), (1.01, 1.105), (1.045, 1.145), (1.08, 1.135), (1.10, 1.155)], .010)
    # the canopy's window, printed over, so only its rubber shows
    d.rounded_rectangle([min(X(.27), X(1.67)), (TOP - 1.735) * PX, max(X(.27), X(1.67)), (TOP - 1.345) * PX], radius=.09 * PX, outline=INK, width=int(.026 * PX)); ink([(.97, 1.73), (.97, 1.35)], .008)
    text('ATTACK OF THE GARAGE DOOR', .90, 1.585, .74, YELLOW, edge=20)
    poly([(0, 1.215), (.50, 1.232), (.515, 1.202), (.50, 1.172), (0, 1.162)], (204, 74, 52)); text('BCgaragedoors.ca', .27, 1.198, .42, WHITE)
    # two kids who saw it: he has his fist up, she has dropped her sandwich
    def ring(cx, cz, rx, rz, fill, line=0): poly([(cx + rx * math.cos(a / 14 * math.pi), cz + rz * math.sin(a / 14 * math.pi)) for a in range(28)], fill, line)
    def kid(x, z, k, skin, shirt, helmet, arms):
        q = lambda pts: [(x + a * k, z + b * k) for a, b in pts]
        poly(q([(-.10, -.10), (-.115, .17), (-.06, .22), (.06, .22), (.115, .17), (.10, -.10)]), shirt, 6)
        for arm in arms: ink(q(arm), .060 * k); ink(q(arm), .044 * k, skin)
        ring(x, z + .315 * k, .082 * k, .098 * k, helmet, 5); ring(x, z + .29 * k, .064 * k, .078 * k, skin); ring(x, z + .252 * k, .020 * k, .028 * k, (84, 24, 26))
        for s in (-1, 1): ring(x + s * .026 * k, z + .312 * k, .015 * k, .017 * k, (250, 250, 250)); ring(x + s * .026 * k, z + .310 * k, .007 * k, .008 * k, INK)
        ink(q([(-.066, .355), (0, .372), (.066, .355)]), .020 * k, helmet)
    kid(.29, .60, 1.05, (198, 142, 108), (170, 38, 44), (52, 50, 44), [[(-.10, .17), (-.20, .25), (-.17, .40)], [(.10, .17), (.19, .06), (.22, -.04)]])
    kid(1.71, .74, .72, (226, 182, 146), (190, 120, 84), (84, 44, 36), [[(-.10, .16), (-.17, .08), (-.08, .10)], [(.10, .16), (.17, .08), (.08, .10)]]); ring(1.70, .805, .068, .029, (232, 196, 84), 5)
    a, b = sorted((X(1.632), X(1.812))); y = lambda z: (TOP - z) * PX; d.rectangle([a, y(.735), b, y(.555)], fill=INK); d.rectangle([a + 8, y(.680), b - 8, y(.612)], fill=WHITE); text('FATHERLY', 1.722, .707, .15, WHITE); text('ADVISORY', 1.722, .646, .155, INK); text('BEWARE GARAGE DOOR', 1.722, .583, .16, WHITE)
    # the film strip
    poly([(strip(z) - .145, z) for z in zs] + [(strip(z) + .145, z) for z in zs[::-1]], INK); ink([(strip(z) + .150, z) for z in zs], .010, WHITE)
    for i in range(6):
        a, b = .43 + i * .242, .43 + i * .242 + .218; m = (a + b) / 2; edge = [a + (b - a) * k / 6 for k in range(7)]; poly([(strip(z) - .092, z) for z in edge] + [(strip(z) + .092, z) for z in edge[::-1]], ((150, 172, 112), (140, 164, 116), (158, 180, 120))[i % 3])
        ink([(strip(m) - .055, m - .02), (strip(m) + .055, m + .03)], .018, (92, 104, 84)); ring(strip(m) - .055, m - .02, .022, .022, (112, 122, 104), 4); ring(strip(m) + .055, m + .03, .022, .022, (112, 122, 104), 4)
    for i in range(33):
        z = .41 + i * .044
        for s in (-1, 1): c = strip(z) + s * .119; poly([(c - .013, z), (c + .013, z), (c + .013, z + .022), (c - .013, z + .022)], WHITE)
    # the front door
    cx, cz = 3.47, .955
    for rx, rz, c in ((.475, .195, (48, 48, 54)), (.465, .186, (74, 72, 82)), (.345, .128, (226, 226, 222)), (.337, .121, (44, 76, 76))): d.ellipse([X(cx) - rx * PX, (TOP - cz - rz) * PX, X(cx) + rx * PX, (TOP - cz + rz) * PX], fill=c)
    def star(x, z, n): poly([(x + n * (1 if i % 2 == 0 else .42) * math.sin(i * math.pi / 5), z + n * (1 if i % 2 == 0 else .42) * math.cos(i * math.pi / 5)) for i in range(10)], WHITE)
    for k in range(5): star(cx + (k - 2) * .085, cz - .155 + abs(k - 2) ** 2 * .003, .021)
    star(cx, cz + .157, .020); g = 1 if nose_right else -1
    text('Great Service', cx - g * .165, cz + .143, .22, WHITE, SERIF); text('Great Savings', cx + g * .165, cz + .143, .22, WHITE, SERIF)
    text('Best Choice', cx, cz + .038, .56, WHITE, SERIF); text('Garage Doors', cx, cz - .038, .46, WHITE, SERIF); text('bcgaragedoors.ca', cx, cz - .090, .26, WHITE, SERIF); text('Repair Specialist', 3.62, 1.215, .70, (44, 46, 50), SLANT)
    return im.resize((2048, H // S), Image.LANCZOS)

if __name__ == '__main__':
    both = Image.new('RGB', (2048, 2 * int(1.46 * 2048 / 5.42))); both.paste(truck(True).convert('RGB'), (0, 0)); both.paste(truck(False).convert('RGB'), (0, both.height // 2))
    out = ROOT / 'tools/truck_wrap.webp'; both.save(out, quality=90, method=6); both.save(sys.argv[1] if len(sys.argv) > 1 else 'preview.jpg'); print('wrap', out.stat().st_size // 1024, 'KB', both.size)
