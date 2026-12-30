"""The letters of Seawall as pen strokes. tools/make_font.py inks, spaces and writes them."""
import math, unicodedata
from shapely.geometry import LineString

CAP, XH, ASC, DESC = 700, 512, 735, -190
OVER = 9   # how far round letters pass the lines
N = 2.35   # superellipse exponent: rounder than a square, squarer than a circle


def even(pts, step=9.0):
    """The same curve with points at even distances, so no stretch of it shows a corner."""
    L = LineString(pts); n = max(4, round(L.length / step)); return [L.interpolate(i / n, normalized=True).coords[0] for i in range(n + 1)]

def arc(cx, cy, rx, ry, a0, a1):
    out = []
    for i in range(721):
        t = math.radians(a0 + (a1 - a0) * i / 720); c, s = math.cos(t), math.sin(t)
        out.append((cx + rx * math.copysign(abs(c) ** (2 / N), c), cy + ry * math.copysign(abs(s) ** (2 / N), s)))
    return even(out)

def bez(a, b, c, d):
    return even([tuple((1 - t) ** 3 * a[k] + 3 * (1 - t) ** 2 * t * b[k] + 3 * (1 - t) * t * t * c[k] + t ** 3 * d[k] for k in (0, 1)) for t in (i / 200 for i in range(201))])

def aim(pts, to):
    """The curve up to where it points straight at `to`, then a line there."""
    best = min(range(len(pts) // 3, len(pts) - 1), key=lambda i: abs(math.remainder(math.atan2(pts[i + 1][1] - pts[i][1], pts[i + 1][0] - pts[i][0]) - math.atan2(to[1] - pts[i][1], to[0] - pts[i][0]), math.tau)))
    return pts[:best + 1] + [to]


class S(list):
    """One stroke. k: weight against the glyph's own, thin: (start, end) width where it leaves a stem, ends: False leaves the ends as they fall, or (start, end)."""
    def __init__(self, pts, k=1.0, thin=(1, 1), ends=True): super().__init__(pts); self.k, self.thin, self.ends = k, thin, ends


class Shape(list):
    """A corner-to-corner shape, for the marks that aren't a stroke."""


def glyphs(sw, wide, con, lower):
    """{character: (width, [strokes])}. sw: upright stroke, wide: width of an H, con: how much thinner level strokes are."""
    H, V = sw / 2, sw / con / 2           # half a stroke, across and up
    B, T = V, CAP - V; M = CAP / 2 + 8    # stroke centres: baseline, caps, middle
    b, t = B - OVER, T + OVER             # the same for round letters
    heavy = sw > 120; G = {}
    def cols(w): return H, w - H, w / 2
    def add(ch, w, *s): G[ch] = (w, [x if isinstance(x, (S, Shape)) else S(x) for x in s])
    def dot(x, y, k=1.0): return S([(x, y - .25), (x, y + .25)], k)
    def shoulder(x0, x1, y0, top, to):   # out of a stem at (x0, y0), over the top at `to`
        s = x1 - x0; return bez((x0, y0), (x0 + s * .03, y0 + (top - y0) * .74), (x0 + s * .20, top), (to, top))
    flip = lambda pts, w: [(w - x, y) for x, y in pts]

    w = wide; L, R, C = cols(w); rx = R - L
    wo = wide * 1.07; oL, oR, oC = cols(wo); E = (oC, CAP / 2, (oR - oL) / 2, CAP / 2 - V + OVER)
    end = 27 if heavy else 33
    add("O", wo, arc(*E, 0, 360)); add("C", wo * .97, arc(wo * .485, CAP / 2, wo * .485 - H, E[3], end, 360 - end)); add("Q", wo, arc(*E, 0, 360), S([(oC + rx * (.3 if heavy else .14), 100 if heavy else 176), (oR + H * .55, 0)], ends=(False, True)))
    add("G", wo, arc(*E, end, 355) + [(oR, CAP / 2 - 8), (oC + (0 if heavy else rx * .08), CAP / 2 - 8)])
    add("0", w, arc(C, CAP / 2, rx / 2, E[3], 0, 360))
    k = L + rx * .36; add("D", w * 1.02, [(k + 1, B), (L, B), (L, T), (k, T)] + arc(k, CAP / 2, R + w * .02 - k, CAP / 2 - V, 90, -90))
    k = L + rx * .5
    add("B", w, [(k, M), (L, M), (L, T), (k, T)] + arc(k, (T + M) / 2, R - k - rx * .07, (T - M) / 2, 90, -90), [(L, M), (L, B), (k, B)] + arc(k, (M + B) / 2, R - k, (M - B) / 2, -90, 90))
    m = M - 26; bowl = [(L, B), (L, T), (k, T)] + arc(k, (T + m) / 2, R - k, (T - m) / 2, 90, -90) + [(L, m)]
    add("P", w, bowl); add("R", w * 1.01, bowl, [(C - rx * .04, m + V * .4), (R + H * .1, 0)])
    r2, r3 = (t - M) / 2, (M - b) / 2; sL = L + 5
    ess = arc(C, M + r2, C - sL, r2, 8 if heavy else 16, 180) + bez((sL, M + r2), (sL, M - r2 * .22), (R, M + r3 * .30), (R, b + r3))[1:] + arc(C, b + r3, rx / 2, r3, 0, -172 if heavy else -164)[1:]
    add("S", w, ess)
    j = w * .88; add("J", j, [(j - H, T), (j - H, b + 180)] + arc(j / 2, b + 180, j / 2 - H, 180, 0, -170)[1:])
    add("U", w, [(L, T), (L, b + 205)] + arc(C, b + 205, rx / 2, 205, 180, 360)[1:] + [(R, T)])
    a = wide * 1.12; aL, aR, aC = cols(a); e = H * .12
    add("A", a, [(aL - e, 0), (aC, CAP + V * .1), (aR + e, 0)], S([(aL + (aR - aL) * .2, 205), (aR - (aR - aL) * .2, 205)], .94))
    add("V", a, [(aL - e, CAP), (aC, -V * .1), (aR + e, CAP)]); add("X", a, [(aL - e, CAP), (aR + e, 0)], [(aR, CAP), (aL, 0)])
    add("Y", a, [(aL - e, CAP), (aC, M - 52), (aR + e, CAP)], [(aC, M - 40), (aC, B)])
    add("E", w * .86, [(w * .86, T), (L, T), (L, B), (w * .86, B)], [(L, M), (w * .79, M)]); add("F", w * .82, [(w * .82, T), (L, T), (L, B)], [(L, M - 12), (w * .75, M - 12)])
    add("H", w, [(L, B), (L, T)], [(R, B), (R, T)], [(L, M), (R, M)]); add("I", sw, [(H, B), (H, T)]); add("L", w * .8, [(L, T), (L, B), (w * .8, B)])
    kw = w * 1.05; kR = kw - H; jx, jy = L + (kR - L) * .36, M + 4; g = (CAP - jy) / (kR - jx)
    add("K", kw, [(L, B), (L, T)], S([(kR, CAP), (L, jy - (jx - L) * g)], ends=(True, False)), [(jx - H * .1, jy + 6), (kR + H * .25, 0)])
    mw = wide * 1.32; mL, mR, mC = cols(mw); q = H * .3; add("M", mw, [(mL, B), (mL, T)], [(mR, B), (mR, T)], [(mL + q, CAP), (mC, 150 if heavy else 130), (mR - q, CAP)])
    nw = w * 1.05; add("N", nw, [(L, B), (L, T)], [(nw - H, B), (nw - H, T)], [(L + q, CAP), (nw - H - q, 0)])
    add("T", w, [(L - H, T), (R + H, T)], [(C, T - V), (C, B)])
    ww = wide * 1.6; wL, wR, wC = cols(ww); q = (wR - wL) * .24; add("W", ww, [(wL - e, CAP), (wL + q, -V * .1), (wC, CAP + V * .1), (wR - q, -V * .1), (wR + e, CAP)])
    add("Z", w * .97, [(H * .35, T), (w * .97 - H * 1.15, T), (H * 1.15, B), (w * .97, B)])
    n1 = wide * .6; add("1", n1, S([(H * .2, T - 118), (n1 - H, T - 4)], .92, ends=False), [(n1 - H, T), (n1 - H, B)])
    add("2", w, aim(arc(C, t - 190, rx / 2, 190, 170, -60), (L + H * .22, B)) + [(R + H * .7, B)])
    add("3", w, S(arc(C, M + r2, rx / 2 - 8, r2, 170, -90) + [(C - rx * .12, M)]), S([(C - rx * .12, M)] + arc(C, b + r3, rx / 2, r3, 90, -170)))
    f4 = w * 1.06; x4 = f4 - H - rx * .2; add("4", f4, [(x4, B), (x4, T)], S([(x4 - H * .2, CAP), (H * .75, 178), (f4, 178)]))
    f5 = 462 - V; f = (f5 + b) / 2; add("5", w, S([(R + H * .4, T), (L + 10, T), (L + 4, f5 - (128 if heavy else 178))], ends=False), S(shoulder(L + 4, R, f5 - (118 if heavy else 165), f5, C + rx * .02) + arc(C + rx * .02, f, R - C - rx * .02, f - b, 90, -90)[1:] + arc(C + rx * .02, f, C + rx * .02 - L, f - b, -90, -168)[1:], thin=(.6, 1), ends=(False, True)))
    c6 = 230; six = arc(C, c6, rx / 2, c6 - b, 0, 360); top = [(L, c6), (L, t - 225)] + arc(C, t - 225, rx / 2, 225, 180, 22)[1:]
    add("6", w, six, S(top)); add("9", w, [(w - x, CAP - y) for x, y in six], S([(w - x, CAP - y) for x, y in top]))
    add("8", w, arc(C, M + r2, rx / 2 - 10, r2, 0, 360), arc(C, b + r3, rx / 2, r3, 0, 360)); add("7", w * .96, [(H * .3, T), (w * .96 - H * 1.05, T), (L + rx * .2, 0)])
    # marks
    dk = 1.0 if heavy else 1.14; D = sw * dk / 2; Dv = D / con; cw = sw * dk
    comma = lambda x, y: [Shape([(x - D, y + Dv), (x + D, y + Dv), (x + D, y - Dv * .55), (x + D * .12, y - Dv - 104), (x - D * .92, y - Dv - 104), (x - D * .28, y - Dv), (x - D, y - Dv)])]
    add(".", cw, dot(D, Dv, dk)); add(",", cw, *comma(D, Dv)); add(":", cw, dot(D, Dv, dk), dot(D, 410, dk)); add(";", cw, *comma(D, Dv), dot(D, 410, dk)); add("·", cw, dot(D, 300, dk))
    add("…", cw * 4.6, *[dot(D + cw * 1.8 * i, Dv, dk) for i in range(3)]); add("!", cw, [(D, T), (D, 262)], dot(D, Dv, dk)); add("¡", cw, [(D, B - 160), (D, 280)], dot(D, 430, dk))
    add("'", sw, [(H, T), (H, T - 130)]); add('"', sw * 2.6, [(H, T), (H, T - 130)], [(sw * 2.1, T), (sw * 2.1, T - 130)])
    hi = CAP - Dv; q1 = lambda x: comma(x, hi); q0 = lambda x: [Shape([(2 * x - px, 2 * hi - 104 - py) for px, py in st]) for st in comma(x, hi)]
    add("’", cw, *q1(D)); add("‘", cw, *q0(D)); add("”", cw * 2.5, *q1(D), *q1(D + cw * 1.4)); add("“", cw * 2.5, *q0(D), *q0(D + cw * 1.4))
    qw = w * .9; qr = 180; add("?", qw, arc(qw / 2, t - qr, qw / 2 - H, qr, 172, 0) + bez((qw - H, t - qr), (qw - H, t - qr - 130), (qw / 2, t - qr - 110), (qw / 2, 215 + V))[1:] + [(qw / 2, 215 + V - 26)], dot(qw / 2, Dv, dk))
    d = wide * .6; add("-", d, [(0, 292), (d, 292)]); add("–", d * 1.6, [(0, 292), (d * 1.6, 292)]); add("—", d * 2.4, [(0, 292), (d * 2.4, 292)]); add("_", w, [(0, -70), (w, -70)])
    sl = .8 if heavy else 1; add("/", w * .85, S([(H * .8, -70), (w * .85 - H * .8, CAP + 50)], sl)); add("|", sw, S([(H, -120), (H, CAP + 60)], sl))
    pk = .8 if heavy else 1; add("+", w, S([(0, 300), (w, 300)], pk), S([(C, 300 - w * .42), (C, 300 + w * .42)], pk)); add("=", w, S([(0, 205), (w, 205)], pk), S([(0, 395), (w, 395)], pk))
    z = w * .8; add("×", z, S([(H * .8, 480), (z - H * .8, 120)], pk), S([(z - H * .8, 480), (H * .8, 120)], pk)); add("<", z, S([(z - H * .6, 520), (H * 1.3, 300), (z - H * .6, 80)], pk)); add(">", z, S([(H * .6, 520), (z - H * 1.3, 300), (H * .6, 80)], pk))
    p = wide * .56; add("(", p, S(arc(p * 1.2, 300, p * 1.2 - H, 470, 122, 238), pk)); add(")", p, S(flip(arc(p * 1.2, 300, p * 1.2 - H, 470, 122, 238), p), pk))
    add("[", p, [(p, T + 50), (H, T + 50), (H, -100 + V), (p, -100 + V)]); add("]", p, [(0, T + 50), (p - H, T + 50), (p - H, -100 + V), (0, -100 + V)])
    add("$", w, S(ess, .92), S([(C, CAP + 62), (C, T - (0 if heavy else 0))], .72 if heavy else .85), S([(C, B), (C, -62)], .72 if heavy else .85))
    hk = .66 if heavy else .86; hh = w * 1.16; add("#", hh, S([(hh * .22, 0), (hh * .36, CAP)], hk), S([(hh * .62, 0), (hh * .76, CAP)], hk), S([(0, 225), (hh * .95, 225)], hk), S([(hh * .05, 475), (hh, 475)], hk))
    ck = .74 if heavy else .84; hp = H * ck; s6 = w * (.33 if heavy else .3); cy = 158 if heavy else 150; pw = w * 1.75
    add("%", pw, S(arc(s6, CAP - cy - 2, s6 - hp, cy - V * ck + OVER, 0, 360), ck), S(arc(pw - s6, cy + 2, s6 - hp, cy - V * ck + OVER, 0, 360), ck), S([(pw * .31, 0), (pw * .69, CAP)], ck))
    # &: an eight that opens to the right, with a leg through it
    aw = w * 1.18; tx, ty, tr = L + rx * .45, t - 135, rx * (.31 if heavy else .30); lo = (L + rx * .43, 192)
    low = arc(L + rx * .46, 196, rx * .46, 196 - b, 180, 288)
    amp = [(aw + H * .15, 0), (tx - tr * .86, ty - 62)] + arc(tx, ty, tr, 135, 206, -28)[2:-2]
    add("&", aw, S(amp, .88), S(bez(amp[-1], (tx + tr * .5, ty - 175), (L, 330), (L, 196)) + low[1:] + bez(low[-1], (low[-1][0] + 1.1 * rx * .3, low[-1][1] + rx * .12), (aw * .87, 200), (aw * .87, 350))[1:], .88))
    ak = .56 if heavy else .8; h = H * ak; at = wide * 1.75; Y = 292; ir = at * .185; ix = at * .45; sx = ix + ir
    add("@", at, S(arc(at / 2, Y, at / 2 - h, 402, 0, 300), ak, ends=False), S(arc(ix, Y, ir, 168, 0, 360), ak), S([(sx, Y + 165), (sx, Y - 60)] + arc((sx + at - h) / 2, Y - 60, (at - h - sx) / 2, 108, 180, 360)[1:] + [(at - h, Y)], ak, ends=False))
    st = w * .76; add("*", st, *[S([(st / 2, T - 120), (st / 2 + 158 * math.cos(math.radians(u)), T - 120 + 158 * math.sin(math.radians(u)))], .8, ends=False) for u in (90, 162, 234, 306, 18)])
    star = Shape([(400 + rad * math.cos(math.radians(90 + 36 * i)), 340 + rad * math.sin(math.radians(90 + 36 * i))) for i in range(10) for rad in [390 if i % 2 == 0 else 162]])
    add("★", 800, star); add("☆", 800, S([(400 + (x - 400) * .83, 340 + (y - 340) * .83) for x, y in star + star[:1]], 58 / sw, ends=False)); add("●", 560, Shape([(280 + 260 * math.cos(i / 20 * math.pi), 340 + 260 * math.sin(i / 20 * math.pi)) for i in range(40)])); add("▸", 420, Shape([(0, 110), (420, 340), (0, 570)]))
    accents(G, "ACEINOU", CAP - XH + (22 if heavy else 8), .66 if heavy else .92, add)
    if not lower: return G

    # lower case: x-height bowls and arches that thin out where they leave the stem
    n = wide * .905; L, R, C = cols(n); rx = R - L; X = XH - V; x_ = X + OVER; mid = XH / 2; ry = mid - V + OVER; A_, D_ = ASC - V, DESC + V - OVER; thin = .5
    def arch(x0, x1, top, foot, r=212):
        c = x0 + (x1 - x0) * .55; return shoulder(x0, x1, top - 172, top, c) + arc(c, top - r, x1 - c, r, 90, 0)[1:] + [(x1, foot)]
    def bowl(x0, x1):                    # a bowl hanging on a stem at x0
        c = x0 + (x1 - x0) * .52; up = shoulder(x0, x1, x_ - 172, x_, c); return up + arc(c, mid, x1 - c, ry, 90, -90)[1:] + [(x, XH - y) for x, y in up[::-1]][1:]
    o = arc(C, mid, rx / 2, ry, 0, 360); left = S(bowl(L, R), thin=(thin, thin), ends=False); right = S(flip(left, n), thin=(thin, thin), ends=False)
    add("o", n * 1.01, arc(n * .505, mid, n * .505 - H, ry, 0, 360)); add("b", n, left, [(L, B), (L, A_)]); add("d", n, right, [(R, B), (R, A_)]); add("p", n, left, [(L, DESC + V), (L, X)]); add("q", n, right, [(R, DESC + V), (R, X)])
    add("g", n, right, [(R, X), (R, D_ + 155)] + arc(C, D_ + 155, rx / 2, 155, 0, -166)[1:])
    c = n * .94; add("c", c, arc(c / 2, mid, c / 2 - H, ry, 34, 326)); add("e", n, [(L, mid - 10), (R, mid - 10)] + arc(C, mid, rx / 2, ry, 1, 322))
    a = n * .95; aR = a - H; aC = a / 2; lo = 298; kk = L + (aR - L) * .5; foot = shoulder(aR, L, XH - (B - OVER) - 145 - 0, XH - b, kk)
    add("a", a, S(arc(aC, x_ - 168, aC - H, 168, 168, 0) + [(aR, B)]), S([(aR, lo), (kk, lo)] + arc(kk, (lo + b) / 2, kk - L, (lo - b) / 2, 90, 270)[1:] + [(x, XH - y) for x, y in foot[::-1]][1:], thin=(1, thin), ends=False))
    fix = lambda pts: S(pts[:-1] + [(pts[-1][0], 0)], thin=(thin, 1), ends=False)
    ar = arch(L, R, x_, B); add("h", n, [(L, B), (L, A_)], fix(ar)); add("n", n, [(L, B), (L, X)], fix(ar)); add("u", n, [(R, B), (R, X)], S([(n - x, XH - y) for x, y in fix(ar)], thin=(thin, 1), ends=False))
    z = (n * .85) - 2 * H; mw = 2 * z + 2 * H; add("m", mw, [(H, B), (H, X)], fix(arch(H, H + z, x_, B, 190)), fix(arch(H + z, H + 2 * z, x_, B, 190)))
    dy = ASC - Dv + 6; add("i", cw, [(D, B), (D, X)], dot(D, dy, dk)); add("ı", sw, [(H, B), (H, X)])
    jw = sw + n * .17; add("j", jw, [(jw - H, X), (jw - H, D_ + 100)] + arc(jw - H - n * .26, D_ + 100, n * .26, 100, 0, -84)[1:], dot(jw - H, dy, dk))
    lw = sw + n * .19; add("l", lw, [(H, A_), (H, b + 105)] + arc(H + n * .27, b + 105, n * .27, 105, 180, 266)[1:])
    fw = n * .68; fs = H + n * .14; add("f", fw, [(fs, B), (fs, A_ + OVER - 135)] + arc(fs + n * .32, A_ + OVER - 135, n * .32, 135, 180, 96)[1:], S([(0, X), (fw - 14, X)], .96))
    add("t", fw * .98, [(fs, 652 - V), (fs, b + 122)] + arc(fs + n * .3, b + 122, n * .3, 122, 180, 264)[1:], S([(0, X), (fw * .98 - 8, X)], .96))
    rw = n * .66; add("r", rw, [(L, B), (L, X)], S(shoulder(L, L + (R - L) * .95, x_ - 172, x_, L + rx * .52) + [(rw, x_ - 1)], thin=(thin, 1), ends=False))
    s = n * .9; sR = s - H; sC = s / 2; m = mid + 6; h2, h3 = (x_ - m) / 2, (m - b) / 2
    add("s", s, arc(sC, m + h2, sC - H - 4, h2, 20, 180) + bez((H + 4, m + h2), (H + 4, m - h2 * .15), (sR, m + h3 * .22), (sR, b + h3))[1:] + arc(sC, b + h3, sC - H, h3, 0, -160)[1:])
    v = n * 1.02; vL, vR, vC = cols(v); e = H * .16; add("v", v, [(vL - e, XH), (vC, -V * .1), (vR + e, XH)]); add("x", v, [(vL - e, XH), (vR + e, 0)], [(vR, XH), (vL, 0)])
    yr = (vR + e - vC) / (XH + V * .1); hw = H * math.hypot(1, yr)   # y: the short arm stops inside the long one
    meet = lambda o: -V * .1 + o / (2 * yr); short = Shape([(vL - e - hw, XH), (vL - e + hw, XH), (vC + yr * hw / (2 * yr), meet(hw)), (vC - hw / 2, meet(-hw))]); add("y", v, short, [(vR + e, XH), (vC + yr * (DESC + V * .1), DESC)])
    w = n * 1.52; wL, wR, wC = cols(w); q = (wR - wL) * .245; add("w", w, [(wL - e, XH), (wL + q, -V * .1), (wC, XH + V * .1), (wR - q, -V * .1), (wR + e, XH)])
    z = n * .9; add("z", z, [(H * .3, X), (z - H * 1.15, X), (H * 1.15, B), (z, B)])
    kw = n * 1.0; kR = kw - H; jx, jy = L + (kR - L) * .34, 268; g = (XH - jy) / (kR - H * .1 - jx); add("k", kw, [(L, B), (L, A_)], S([(kR - H * .1, XH), (L, jy - (jx - L) * g)], ends=(True, False)), [(jx - H * .1, jy + 6), (kR + H * .3, 0)])
    accents(G, "aceinou", 0, 1, add)
    return G


def accents(G, letters, up, k, add):
    """Every accented form of `letters`: the letter plus its mark, `up` higher than over a small letter."""
    p = lambda *a: [(x, y + up) for x, y in a]
    marks = {"\u0301": [S(p((-12, 582), (62, 716)), k)], "\u0300": [S(p((12, 582), (-62, 716)), k)], "\u0302": [S(p((-98, 582), (0, 696), (98, 582)), k * .8)], "\u0304": [S(p((-90, 640), (90, 640)), k * .9)],
             "\u0308": [S(p((x, 651.7), (x, 652.2)), k) for x in (-84, 84)], "\u0303": [S(bez(*p((-105, 604), (-50, 712), (50, 522), (105, 644))), k * .8, ends=False)], "\u0327": [S([(16, 30), (-24, -140)], k)]}
    for l in letters:
        for m, strokes in marks.items():
            c = unicodedata.normalize("NFC", l + m)
            if len(c) > 1 or (m == "\u0327" and l not in "cC"): continue
            w, base = G["ı" if l == "i" else l]
            tops = [S([(x + w / 2, y) for x, y in s], s.k, ends=s.ends) for s in strokes]
            for t in tops: t.mark = True
            add(c, w, *base, *tops)
