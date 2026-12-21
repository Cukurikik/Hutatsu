#!/usr/bin/env python3
"""Render every Hutatsu logo surface from the ONE master mark.

Master: assets/brand/hutatsu-mark.svg (owner-chosen torii variant 5,
21 Dec 2026: vermilion torii gate + white play hanging in the opening,
cream ground on icon surfaces, 512x512 viewBox). Every PNG below is
derived from that geometry so Home, launcher, TV banner, picker, splash,
iOS/tvOS and web cannot drift into different logos again. The pre-torii mark is retired. Pure stdlib: no PIL on the build boxes. Re-run
after editing the master; the gate test
test/core/branding/logo_gate_test.dart forbids the retired hashes and
the old flutter_launcher_icons / app_icon.png system.
"""
import os, re, struct, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WHITE = (255, 255, 255, 255)
VERMILION = (0xCD, 0x3A, 0x26, 255)
CREAM = (0xF3, 0xEA, 0xD8, 255)  # icon ground of the owner-chosen logo
BLACK = (0, 0, 0, 255)
BG = (0x0B, 0x0B, 0x0F, 255)  # AppColors.defaultBg / launch_bg

def _flatten(d):
    """Flatten one SVG path (M/L/H/V/C/Q/Z, absolute) to polygons."""
    toks = re.findall(r'[MLHVCQZ]|[-\d.]+', d)
    polys, poly, i, cmd, cur, start = [], [], 0, None, (0.0, 0.0), (0.0, 0.0)
    def num():
        nonlocal i; v = float(toks[i]); i += 1; return v
    while i < len(toks):
        if toks[i].isalpha():
            cmd = toks[i]; i += 1
            if cmd == 'Z':
                if len(poly) > 2: polys.append(poly)
                poly, cur = [], start
                continue
        if cmd == 'M':
            if len(poly) > 2: polys.append(poly)
            cur = start = (num(), num()); poly = [cur]; cmd = 'L'
        elif cmd == 'L':
            cur = (num(), num()); poly.append(cur)
        elif cmd == 'H':
            cur = (num(), cur[1]); poly.append(cur)
        elif cmd == 'V':
            cur = (cur[0], num()); poly.append(cur)
        elif cmd == 'C':
            p0 = cur; p1 = (num(), num()); p2 = (num(), num()); p3 = (num(), num())
            for s in range(1, 25):
                t = s / 24; u = 1 - t
                poly.append((u**3*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t**3*p3[0],
                             u**3*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t**3*p3[1]))
            cur = p3
        elif cmd == 'Q':
            p0 = cur; p1 = (num(), num()); p2 = (num(), num())
            for s in range(1, 25):
                t = s / 24; u = 1 - t
                poly.append((u*u*p0[0] + 2*u*t*p1[0] + t*t*p2[0],
                             u*u*p0[1] + 2*u*t*p1[1] + t*t*p2[1]))
            cur = p2
        else:
            raise ValueError('unsupported path command %r' % cmd)
    if len(poly) > 2: polys.append(poly)
    return polys

def master_polys():
    svg = open(os.path.join(ROOT, "assets/brand/hutatsu-mark.svg")).read()
    layers = []
    for pid, fill, d in re.findall(r'<path id="(\w+)" fill="(#[0-9A-Fa-f]+)" d="([^"]+)"', svg):
        color = VERMILION if pid == "torii" else WHITE
        layers.append((pid, color, _flatten(d)))
    assert [l[0] for l in layers] == ["torii", "play"], layers
    return layers

LAYERS = master_polys()  # coordinates in 512x512 master space

class Canvas:
    def __init__(self, w, h, bg=(0, 0, 0, 0)):
        self.w, self.h = w, h
        self.px = bytearray(bg * (w * h))

    def fill(self, polys, color, ox, oy, scale):
        # Even-odd scanline fill; polys are in master space.
        edges = []
        for poly in polys:
            pts = [(ox + x * scale, oy + y * scale) for x, y in poly]
            for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]):
                if y1 != y2:
                    edges.append((min(y1, y2), max(y1, y2), x1, y1, x2, y2))
        r, g, b, a = color
        for y in range(self.h):
            cy = y + 0.5
            xs = []
            for ymin, ymax, x1, y1, x2, y2 in edges:
                if ymin <= cy < ymax:
                    xs.append(x1 + (cy - y1) * (x2 - x1) / (y2 - y1))
            xs.sort()
            row = y * self.w * 4
            for i in range(0, len(xs) - 1, 2):
                x0 = max(0, int(xs[i] + 0.5)); x1 = min(self.w, int(xs[i + 1] + 0.5))
                for x in range(x0, x1):
                    o = row + x * 4
                    ia = 255 - a
                    self.px[o] = (r * a + self.px[o] * ia) // 255
                    self.px[o + 1] = (g * a + self.px[o + 1] * ia) // 255
                    self.px[o + 2] = (b * a + self.px[o + 2] * ia) // 255
                    self.px[o + 3] = a + self.px[o + 3] * ia // 255

    def downsample(self, f):
        if f == 1:
            return self
        out = Canvas(self.w // f, self.h // f)
        for y in range(out.h):
            for x in range(out.w):
                acc = [0, 0, 0, 0]
                for dy in range(f):
                    base = ((y * f + dy) * self.w + x * f) * 4
                    for dx in range(f):
                        o = base + dx * 4
                        for c in range(4):
                            acc[c] += self.px[o + c]
                o = (y * out.w + x) * 4
                for c in range(4):
                    out.px[o + c] = acc[c] // (f * f)
        return out

    def blit(self, src, ox, oy, dw, dh):
        # Nearest-neighbour composite of an RGBA canvas (wordmark) scaled.
        for y in range(dh):
            sy = min(src.h - 1, y * src.h // dh)
            for x in range(dw):
                sx = min(src.w - 1, x * src.w // dw)
                so = (sy * src.w + sx) * 4
                a = src.px[so + 3]
                if a == 0:
                    continue
                o = ((oy + y) * self.w + ox + x) * 4
                ia = 255 - a
                for c in range(3):
                    self.px[o + c] = (src.px[so + c] * a + self.px[o + c] * ia) // 255
                self.px[o + 3] = a + self.px[o + 3] * ia // 255

    def save(self, rel):
        path = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        raw = b"".join(b"\x00" + bytes(self.px[y * self.w * 4:(y + 1) * self.w * 4])
                       for y in range(self.h))
        def chunk(t, d):
            return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
        png = (b"\x89PNG\r\n\x1a\n"
               + chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0))
               + chunk(b"IDAT", zlib.compress(raw, 9))
               + chunk(b"IEND", b""))
        open(path, "wb").write(png)
        print("wrote", rel, f"{self.w}x{self.h}")

    def save_opaque_rgb(self, rel):
        # iOS app icons must not carry an alpha channel (App Store
        # marketing icon rejects transparency). The cream ground is
        # fully opaque, so assert that and write truecolor (type 2)
        # instead of RGBA (type 6) with a useless alpha plane.
        assert all(self.px[i + 3] == 255 for i in range(0, len(self.px), 4)), rel
        path = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        rows = []
        for y in range(self.h):
            row = bytearray()
            base = y * self.w * 4
            for x in range(self.w):
                o = base + x * 4
                row += self.px[o:o + 3]
            rows.append(b"\x00" + bytes(row))
        def chunk(t, d):
            return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
        png = (b"\x89PNG\r\n\x1a\n"
               + chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 2, 0, 0, 0))
               + chunk(b"IDAT", zlib.compress(b"".join(rows), 9))
               + chunk(b"IEND", b""))
        open(path, "wb").write(png)
        print("wrote", rel, f"{self.w}x{self.h} opaque-rgb")

def read_png(rel):
    b = open(os.path.join(ROOT, rel), "rb").read()
    pos, idat = 8, b""
    while pos < len(b):
        ln, typ = struct.unpack(">I4s", b[pos:pos + 8]); data = b[pos + 8:pos + 8 + ln]; pos += 12 + ln
        if typ == b"IHDR":
            w, h, bd, ct = struct.unpack(">IIBB", data[:10])
        elif typ == b"IDAT":
            idat += data
    assert ct == 6 and bd == 8, (rel, ct, bd)
    raw = zlib.decompress(idat); stride = w * 4
    cv = Canvas(w, h); prev = bytearray(stride); i = 0
    for y in range(h):
        f = raw[i]; i += 1; line = bytearray(raw[i:i + stride]); i += stride
        for x in range(stride):
            a = line[x - 4] if x >= 4 else 0; bb = prev[x]; c = prev[x - 4] if x >= 4 else 0
            if f == 1: line[x] = (line[x] + a) & 255
            elif f == 2: line[x] = (line[x] + bb) & 255
            elif f == 3: line[x] = (line[x] + (a + bb) // 2) & 255
            elif f == 4:
                p = a + bb - c; pa, pb, pc = abs(p - a), abs(p - bb), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else bb if pb <= pc else c)) & 255
        cv.px[y * stride:(y + 1) * stride] = line; prev = line
    return cv

def render(w, h, bg, pad_frac, layers=("torii", "play"), wordmark=False):
    ss = 4 if max(w, h) <= 512 else 2 if max(w, h) <= 1600 else 1
    cv = Canvas(w * ss, h * ss, bg)
    if wordmark:
        # Mark left, HUTATSU wordmark right, centred as one lockup.
        mark = int(h * 0.72); wm_h = int(h * 0.34); wm_w = int(wm_h * 545 / 97)
        total = mark + int(h * 0.18) + wm_w
        if total > w * 0.92:
            k = w * 0.92 / total; mark, wm_h, wm_w = int(mark * k), int(wm_h * k), int(wm_w * k)
            total = mark + int(h * 0.18 * k) + wm_w
        x0 = (w - total) // 2
        _draw(cv, x0 * ss, (h - mark) // 2 * ss, mark * ss, layers)
        wm = read_png("assets/icon/wordmark.png")
        small = Canvas(w, h)
        small.blit(wm, x0 + mark + int(h * 0.18), (h - wm_h) // 2, wm_w, wm_h)
        # Composite wordmark at final res after downsampling the mark.
        out = cv.downsample(ss)
        for i in range(0, len(out.px), 4):
            a = small.px[i + 3]
            if a:
                ia = 255 - a
                for c in range(3):
                    out.px[i + c] = (small.px[i + c] * a + out.px[i + c] * ia) // 255
                out.px[i + 3] = 255
        return out
    side = min(w, h) * (1 - 2 * pad_frac)
    _draw(cv, (w - side) / 2 * ss, (h - side) / 2 * ss, side * ss, layers)
    return cv.downsample(ss)

def _draw(cv, ox, oy, side, layers):
    for pid, color, polys in LAYERS:
        if pid in layers:
            cv.fill(polys, color, ox, oy, side / 512)

def main():
    T = (0, 0, 0, 0)
    # In-app marks (Home / shell / TV shell / onboarding chips, splash, About).
    render(384, 384, T, 0.03).save("assets/icon/logo_mark.png")
    render(1024, 1024, T, 0.03).save("assets/brand/hutatsu-mark.png")
    # Square app icon on the cream ground of the owner-chosen logo
    # (About, Discord URL asset, providers hub) + picker preview.
    render(1024, 1024, CREAM, 0.08).save("assets/brand/hutatsu-app-icon.png")
    render(192, 192, CREAM, 0.08).save("assets/icon/preview_torii.png")
    # Android legacy mipmaps + adaptive foreground bitmaps, every alias name
    # carries the same torii artwork (aliases stay for anti-orphan).
    for dens, legacy, fg in [("mdpi", 48, 108), ("hdpi", 72, 162), ("xhdpi", 96, 216),
                             ("xxhdpi", 144, 324), ("xxxhdpi", 192, 432)]:
        for name in ("ic_launcher", "ic_launcher_torii", "ic_launcher_classic"):
            render(legacy, legacy, CREAM, 0.08).save(
                f"android/app/src/main/res/mipmap-{dens}/{name}.png")
        for name in ("ic_launcher_fg", "ic_launcher_torii_fg", "ic_launcher_classic_fg"):
            render(fg, fg, T, 0.14).save(f"android/app/src/main/res/mipmap-{dens}/{name}.png")
        render(legacy, legacy, CREAM, 0.08).save(
            f"assets/brand/icons/android/mipmap-{dens}/ic_launcher_torii.png")
        render(fg, fg, T, 0.14).save(
            f"assets/brand/icons/android/mipmap-{dens}/ic_launcher_torii_fg.png")
    # TV banner (Android leanback) + web OG + tvOS top shelf: mark + wordmark.
    render(320, 180, BLACK, 0, wordmark=True).save(
        "android/app/src/main/res/drawable-xhdpi/tv_banner.png")
    render(1200, 630, BG, 0, wordmark=True).save("site/og.png")
    # iOS app icons (Runner + brand mirror), opaque cream.
    for name, px in [("20x20@1x", 20), ("20x20@2x", 40), ("20x20@3x", 60),
                     ("29x29@1x", 29), ("29x29@2x", 58), ("29x29@3x", 87),
                     ("40x40@1x", 40), ("40x40@2x", 80), ("40x40@3x", 120),
                     ("50x50@1x", 50), ("50x50@2x", 100), ("57x57@1x", 57),
                     ("57x57@2x", 114), ("60x60@2x", 120), ("60x60@3x", 180),
                     ("72x72@1x", 72), ("72x72@2x", 144), ("76x76@1x", 76),
                     ("76x76@2x", 152), ("83.5x83.5@2x", 167), ("1024x1024@1x", 1024)]:
        img = render(px, px, CREAM, 0.08)
        img.save_opaque_rgb(f"ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-{name}.png")
        img.save_opaque_rgb(f"assets/brand/icons/ios/AppIcon.appiconset/Icon-App-{name}.png")
    # iOS launch image: transparent mark (storyboard centres it on dark).
    for suffix, w, h in [("", 168, 185), ("@2x", 336, 370), ("@3x", 504, 555)]:
        render(w, h, T, 0.04).save(
            f"ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{suffix}.png")
    # tvOS layered icon: back = cream, middle = torii, front = play.
    base = "tvos/Runner/Assets.xcassets/AppIcon.brandassets"
    for stack, sizes in [("App Icon - Large", [(1280, 768, ""), (2560, 1536, "@2x")]),
                         ("App Icon - Small", [(400, 240, ""), (800, 480, "@2x")])]:
        kind = "large" if "Large" in stack else "small"
        for w, h, suffix in sizes:
            Canvas(w, h, CREAM).save(
                f"{base}/{stack}.imagestack/Back.imagestacklayer/Content.imageset/{kind}_back{suffix}.png")
            render(w, h, T, 0.16, layers=("torii",)).save(
                f"{base}/{stack}.imagestack/Middle.imagestacklayer/Content.imageset/{kind}_middle{suffix}.png")
            render(w, h, T, 0.16, layers=("play",)).save(
                f"{base}/{stack}.imagestack/Front.imagestacklayer/Content.imageset/{kind}_front{suffix}.png")
    for name, sizes in [("Top Shelf Image", [(1920, 720, ""), (3840, 1440, "@2x")]),
                        ("Top Shelf Image Wide", [(2320, 720, ""), (4640, 1440, "@2x")])]:
        fn = "top_shelf" if name == "Top Shelf Image" else "top_shelf_wide"
        for w, h, suffix in sizes:
            render(w, h, BLACK, 0, wordmark=True).save(
                f"{base}/{name}.imageset/{fn}{suffix}.png")
    # Web favicon + brand app-icon SVG: master paths on the cream ground.
    svg = open(os.path.join(ROOT, "assets/brand/hutatsu-mark.svg")).read()
    inner = "".join(re.findall(r'<path id="(?:torii|play)"[^>]*/>', svg))
    for rel, rx in [("site/icon.svg", 96), ("cloudflare/pages-landing/public/favicon.svg", 96),
                    ("assets/brand/hutatsu-app-icon.svg", 0)]:
        open(os.path.join(ROOT, rel), "w").write(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">'
            f'<rect width="512" height="512" rx="{rx}" fill="#F3EAD8"/>{inner}</svg>\n')
        print("wrote", rel)
    # Horizontal lockups: torii mark + the existing HUTATSU lettering
    # group (kept from the previous lockup SVGs; only the mark changed).
    for rel, text_fill, bg in [
            ("assets/brand/hutatsu-logo-for-dark.svg", "#FFFFFF", None),
            ("assets/brand/hutatsu-logo-for-light.svg", "#1A1A2E", None)]:
        old = open(os.path.join(ROOT, rel)).read()
        group = re.search(r'(<g fill="#[0-9A-Fa-f]+" transform="translate\(540 352\).*?</g>)', old, re.S).group(1)
        group = re.sub(r'<g fill="#[0-9A-Fa-f]+"', f'<g fill="{text_fill}"', group, count=1)
        mark = "".join(
            f'<g transform="translate(14,14) scale(0.945)">{p}</g>'
            for p in re.findall(r'<path id="(?:torii|play)"[^>]*/>', svg))
        open(os.path.join(ROOT, rel), "w").write(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1694 512">'
            + mark + group + "</svg>\n")
        print("wrote", rel)
    # Lockup PNGs: mark left, wordmark right (white on dark, navy on light).
    for rel, bg, tint in [
            ("assets/brand/hutatsu-logo-for-dark.png", BG, WHITE),
            ("assets/brand/hutatsu-logo-for-light.png", CREAM, (0x1A, 0x1A, 0x2E, 255))]:
        cv = Canvas(1694, 512, bg)
        _draw(cv, 14, 14, 484, ("torii", "play"))
        wm = read_png("assets/icon/wordmark.png")
        for i in range(0, len(wm.px), 4):
            if wm.px[i + 3]:
                wm.px[i], wm.px[i + 1], wm.px[i + 2] = tint[0], tint[1], tint[2]
        cv.blit(wm, 570, 170, 1000, 178)
        cv.save(rel)

if __name__ == "__main__":
    main()
