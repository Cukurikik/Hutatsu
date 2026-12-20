#!/usr/bin/env python3
"""Render every Hutatsu logo surface from the ONE master mark.

Master: assets/brand/hutatsu-mark.svg (white crescent + red katana slash,
512x512 viewBox, polygon paths only). Every PNG below is derived from that
geometry so Home, launcher, TV banner, picker, splash, iOS/tvOS and web
cannot drift into different logos again (ronde R-B1). Pure stdlib: no PIL
on the build boxes. Re-run after editing the master; the gate test
test/core/branding/logo_gate_test.dart forbids the pre-R-B1 hashes.
"""
import os, re, struct, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WHITE = (255, 255, 255, 255)
RED = (0xF8, 0x0C, 0x19, 255)
BLACK = (0, 0, 0, 255)
BG = (0x0B, 0x0B, 0x0F, 255)  # AppColors.defaultBg / launch_bg

def master_polys():
    svg = open(os.path.join(ROOT, "assets/brand/hutatsu-mark.svg")).read()
    m = re.search(r'translate\(([-\d.]+),([-\d.]+)\) scale\(([-\d.]+)\)', svg)
    tx, ty, sc = float(m.group(1)), float(m.group(2)), float(m.group(3))
    layers = []
    for pid, fill, d in re.findall(r'<path id="(\w+)" fill="(#[0-9A-Fa-f]+)" d="([^"]+)"', svg):
        polys = []
        for sub in d.split("M"):
            pts = [(float(x) * sc + tx, float(y) * sc + ty)
                   for x, y in re.findall(r'([-\d.]+),([-\d.]+)', sub)]
            if len(pts) > 2:
                polys.append(pts)
        color = WHITE if pid == "mark" else RED
        layers.append((pid, color, polys))
    assert [l[0] for l in layers] == ["mark", "slash"], layers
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

def render(w, h, bg, pad_frac, layers=("mark", "slash"), wordmark=False):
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
    # Square app icon on black (About, Discord URL asset, providers hub,
    # flutter_launcher_icons source) + picker preview.
    render(1024, 1024, BLACK, 0.14).save("assets/icon/app_icon.png")
    render(1024, 1024, BLACK, 0.14).save("assets/brand/hutatsu-app-icon.png")
    render(192, 192, BLACK, 0.14).save("assets/icon/preview_crescent.png")
    # Android legacy mipmaps + adaptive foreground bitmaps, every alias name
    # carries the same crescent artwork (aliases stay for anti-orphan).
    for dens, legacy, fg in [("mdpi", 48, 108), ("hdpi", 72, 162), ("xhdpi", 96, 216),
                             ("xxhdpi", 144, 324), ("xxxhdpi", 192, 432)]:
        for name in ("ic_launcher", "ic_launcher_crescent", "ic_launcher_classic"):
            render(legacy, legacy, BLACK, 0.14).save(
                f"android/app/src/main/res/mipmap-{dens}/{name}.png")
        for name in ("ic_launcher_fg", "ic_launcher_crescent_fg", "ic_launcher_classic_fg"):
            render(fg, fg, T, 0.17).save(f"android/app/src/main/res/mipmap-{dens}/{name}.png")
        render(legacy, legacy, BLACK, 0.14).save(
            f"assets/brand/icons/android/mipmap-{dens}/ic_launcher_crescent.png")
        render(fg, fg, T, 0.17).save(
            f"assets/brand/icons/android/mipmap-{dens}/ic_launcher_crescent_fg.png")
    # TV banner (Android leanback) + web OG + tvOS top shelf: mark + wordmark.
    render(320, 180, BLACK, 0, wordmark=True).save(
        "android/app/src/main/res/drawable-xhdpi/tv_banner.png")
    render(1200, 630, BG, 0, wordmark=True).save("site/og.png")
    # iOS app icons (Runner + brand mirror), opaque black.
    for name, px in [("20x20@1x", 20), ("20x20@2x", 40), ("20x20@3x", 60),
                     ("29x29@1x", 29), ("29x29@2x", 58), ("29x29@3x", 87),
                     ("40x40@1x", 40), ("40x40@2x", 80), ("40x40@3x", 120),
                     ("50x50@1x", 50), ("50x50@2x", 100), ("57x57@1x", 57),
                     ("57x57@2x", 114), ("60x60@2x", 120), ("60x60@3x", 180),
                     ("72x72@1x", 72), ("72x72@2x", 144), ("76x76@1x", 76),
                     ("76x76@2x", 152), ("83.5x83.5@2x", 167), ("1024x1024@1x", 1024)]:
        img = render(px, px, BLACK, 0.14)
        img.save(f"ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-{name}.png")
        img.save(f"assets/brand/icons/ios/AppIcon.appiconset/Icon-App-{name}.png")
    # iOS launch image: transparent mark (storyboard centres it on dark).
    for suffix, w, h in [("", 168, 185), ("@2x", 336, 370), ("@3x", 504, 555)]:
        render(w, h, T, 0.04).save(
            f"ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{suffix}.png")
    # tvOS layered icon: back = black, middle = crescent, front = katana.
    base = "tvos/Runner/Assets.xcassets/AppIcon.brandassets"
    for stack, sizes in [("App Icon - Large", [(1280, 768, ""), (2560, 1536, "@2x")]),
                         ("App Icon - Small", [(400, 240, ""), (800, 480, "@2x")])]:
        kind = "large" if "Large" in stack else "small"
        for w, h, suffix in sizes:
            Canvas(w, h, BLACK).save(
                f"{base}/{stack}.imagestack/Back.imagestacklayer/Content.imageset/{kind}_back{suffix}.png")
            render(w, h, T, 0.16, layers=("mark",)).save(
                f"{base}/{stack}.imagestack/Middle.imagestacklayer/Content.imageset/{kind}_middle{suffix}.png")
            render(w, h, T, 0.16, layers=("slash",)).save(
                f"{base}/{stack}.imagestack/Front.imagestacklayer/Content.imageset/{kind}_front{suffix}.png")
    for name, sizes in [("Top Shelf Image", [(1920, 720, ""), (3840, 1440, "@2x")]),
                        ("Top Shelf Image Wide", [(2320, 720, ""), (4640, 1440, "@2x")])]:
        fn = "top_shelf" if name == "Top Shelf Image" else "top_shelf_wide"
        for w, h, suffix in sizes:
            render(w, h, BLACK, 0, wordmark=True).save(
                f"{base}/{name}.imageset/{fn}{suffix}.png")
    # Web favicon + brand app-icon SVG: master paths on dark ground.
    svg = open(os.path.join(ROOT, "assets/brand/hutatsu-mark.svg")).read()
    inner = re.search(r'(<g transform=.*?</g>)', svg, re.S).group(1)
    for rel, rx in [("site/icon.svg", 96), ("assets/brand/hutatsu-app-icon.svg", 0)]:
        open(os.path.join(ROOT, rel), "w").write(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">'
            f'<rect width="512" height="512" rx="{rx}" fill="#0B0B0F"/>{inner}</svg>\n')
        print("wrote", rel)

if __name__ == "__main__":
    main()
