#!/usr/bin/env python3
"""Generates the addon textures (white PNGs with rounded corners and alpha).

The game tints each texture with SetVertexColor, so they are white. The
9-slice cut is done in game with SetTextureSliceMargins (margin = radius).
No dependencies: writes the PNG by hand with zlib.
"""
import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "MessengerChat" / "Media"
SS = 4  # supersampling for antialiasing


def rounded(size, radius):
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            hits = 0
            for sy in range(SS):
                for sx in range(SS):
                    px = x + (sx + 0.5) / SS
                    py = y + (sy + 0.5) / SS
                    cx = min(max(px, radius), size - radius)
                    cy = min(max(py, radius), size - radius)
                    if (px - cx) ** 2 + (py - cy) ** 2 <= radius ** 2:
                        hits += 1
            alpha = round(255 * hits / (SS * SS))
            row += bytes((255, 255, 255, alpha))
        rows.append(bytes(row))
    return rows


def dashed_outline(size, radius, thickness=1.5, dash=3):
    """Dashed rounded outline. The straight edges are repeated (9-slice
    Tiled mode), so the dash period divides the core (size - 2r)."""
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            hits = 0
            for sy in range(SS):
                for sx in range(SS):
                    px = x + (sx + 0.5) / SS
                    py = y + (sy + 0.5) / SS
                    cx = min(max(px, radius), size - radius)
                    cy = min(max(py, radius), size - radius)
                    d = ((px - cx) ** 2 + (py - cy) ** 2) ** 0.5
                    if radius - thickness <= d <= radius:
                        # stroke along the edge: position by the free coordinate
                        along = px if cx == px else py
                        if int(along // dash) % 2 == 0:
                            hits += 1
            alpha = round(255 * hits / (SS * SS))
            row += bytes((255, 255, 255, alpha))
        rows.append(bytes(row))
    return rows


def _inside(px, py, size, radii):
    """Point inside a size x size rectangle with a radius per corner
    (top left, top right, bottom right, bottom left)."""
    tl, tr, br, bl = radii
    for r, cx, cy, inx, iny in (
        (tl, tl, tl, px < tl, py < tl),
        (tr, size - tr, tr, px > size - tr, py < tr),
        (br, size - br, size - br, px > size - br, py > size - br),
        (bl, bl, size - bl, px < bl, py > size - bl),
    ):
        if r > 0 and inx and iny:
            return (px - cx) ** 2 + (py - cy) ** 2 <= r ** 2
    return 0 <= px <= size and 0 <= py <= size


def corners(size, radii, outline=None):
    """Shape with a radius per corner. With `outline`, only the outline with that
    thickness (the inner shape has radius r - thickness)."""
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            hits = 0
            for sy in range(SS):
                for sx in range(SS):
                    px = x + (sx + 0.5) / SS
                    py = y + (sy + 0.5) / SS
                    if not _inside(px, py, size, radii):
                        continue
                    if outline is not None:
                        t = outline
                        inner = tuple(max(r - t, 0) for r in radii)
                        if t <= px <= size - t and t <= py <= size - t and \
                                _inside(px - t, py - t, size - 2 * t, inner):
                            continue
                    hits += 1
            alpha = round(255 * hits / (SS * SS))
            row += bytes((255, 255, 255, alpha))
        rows.append(bytes(row))
    return rows


def stripe(size, radii, side, thickness=3):
    """Channel stripe: the part of the shape that disappears when it is shifted
    `thickness` px inward, on side `side` ("left"/"right"). It follows
    the corner curves and tapers at the ends, like a thick side border."""
    sign = 1 if side == "left" else -1
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            hits = 0
            for sy in range(SS):
                for sx in range(SS):
                    px = x + (sx + 0.5) / SS
                    py = y + (sy + 0.5) / SS
                    if _inside(px, py, size, radii) and \
                            not _inside(px - sign * thickness, py, size, radii):
                        hits += 1
            alpha = round(255 * hits / (SS * SS))
            row += bytes((255, 255, 255, alpha))
        rows.append(bytes(row))
    return rows


def sheen(size, radii, top=0.10, line=0.10):
    """Bubble sheen (depth): white fading from top to bottom, plus a
    1 px line at the top. Painted over the fill; the 9-slice stretches the middle,
    so the gradient follows the bubble's height."""
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            acc = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    px = x + (sx + 0.5) / SS
                    py = y + (sy + 0.5) / SS
                    if not _inside(px, py, size, radii):
                        continue
                    a = top * max(0.0, 1 - py / size)
                    # light line: only near the top edge of the shape
                    if not _inside(px, py - 1.0, size, radii):
                        a += line
                    acc += a
            row += bytes((255, 255, 255, min(255, round(255 * acc / (SS * SS)))))
        rows.append(bytes(row))
    return rows


def shadow(size=48, inset=8, radius=10, blur=7.0):
    """Soft shadow of a rounded rectangle (black via vertex color):
    opaque inside the shape and fading over `blur` px outside it."""
    rows = []
    x0, y0, x1, y1 = inset, inset, size - inset, size - inset
    for y in range(size):
        row = bytearray()
        for x in range(size):
            px, py = x + 0.5, y + 0.5
            cx = min(max(px, x0 + radius), x1 - radius)
            cy = min(max(py, y0 + radius), y1 - radius)
            d = ((px - cx) ** 2 + (py - cy) ** 2) ** 0.5 - radius
            t = 1.0 if d <= 0 else max(0.0, 1 - d / blur)
            t = t * t * (3 - 2 * t)  # smooths the falloff
            row += bytes((255, 255, 255, round(255 * t)))
        rows.append(bytes(row))
    return rows


def grip(size=16):
    """Resize grip: two diagonal strokes in the bottom right corner."""
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            hits = 0
            for sy in range(SS):
                for sx in range(SS):
                    px = x + (sx + 0.5) / SS
                    py = y + (sy + 0.5) / SS
                    d = px + py
                    if (abs(d - 2 * size + 4) < 1.1 or abs(d - 2 * size + 10) < 1.1) and \
                            px < size - 1.5 and py < size - 1.5:
                        hits += 1
            alpha = round(255 * hits / (SS * SS))
            row += bytes((255, 255, 255, alpha))
        rows.append(bytes(row))
    return rows


def chevron(size=16, thickness=2.2):
    """Upward chevron (^), white: the tab overflow button."""
    a, b, c = (3.5, size - 5.5), (size / 2, 5.0), (size - 3.5, size - 5.5)

    def seg_dist(px, py, p, q):
        dx, dy = q[0] - p[0], q[1] - p[1]
        t = max(0.0, min(1.0, ((px - p[0]) * dx + (py - p[1]) * dy) / (dx * dx + dy * dy)))
        return ((px - p[0] - t * dx) ** 2 + (py - p[1] - t * dy) ** 2) ** 0.5

    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            hits = 0
            for sy in range(SS):
                for sx in range(SS):
                    px = x + (sx + 0.5) / SS
                    py = y + (sy + 0.5) / SS
                    if min(seg_dist(px, py, a, b), seg_dist(px, py, b, c)) <= thickness / 2:
                        hits += 1
            row += bytes((255, 255, 255, round(255 * hits / (SS * SS))))
        rows.append(bytes(row))
    return rows


def _in_rrect(px, py, x0, y0, x1, y1, r):
    if px < x0 or px > x1 or py < y0 or py > y1:
        return False
    cx = min(max(px, x0 + r), x1 - r)
    cy = min(max(py, y0 + r), y1 - r)
    return (px - cx) ** 2 + (py - cy) ** 2 <= r * r


def _in_tri(px, py, a, b, c):
    def side(p1, p2):
        return (px - p2[0]) * (p1[1] - p2[1]) - (p1[0] - p2[0]) * (py - p2[1])
    d1, d2, d3 = side(a, b), side(b, c), side(c, a)
    neg = d1 < 0 or d2 < 0 or d3 < 0
    pos = d1 > 0 or d2 > 0 or d3 > 0
    return not (neg and pos)


def logo(size=128):
    """Logo: two overlapping speech bubbles (clay behind, cream in
    front with the three "typing" dots), in the Moderno theme colors.
    Drawn on a 128 px reference and scaled to `size`."""
    k = 128.0 / size
    clay, cream, ink = (217, 119, 87), (250, 249, 245), (38, 38, 36)
    gap = 5  # cutout around the front bubble (gives depth)

    def back(x, y):
        return _in_rrect(x, y, 44, 10, 120, 74, 20) or _in_tri(x, y, (92, 66), (112, 66), (118, 92))

    def front(x, y, grow=0):
        return _in_rrect(x, y, 8 - grow, 38 - grow, 94 + grow, 108 + grow, 22 + grow) or \
            _in_tri(x, y, (20 - grow, 96), (44 + grow, 96), (8 - grow * 1.6, 124 + grow * 1.2))

    dots = [(30, 73), (51, 73), (72, 73)]

    rows = []
    for py in range(size):
        row = bytearray()
        for px in range(size):
            acc = [0.0, 0.0, 0.0, 0.0]
            for sy in range(SS):
                for sx in range(SS):
                    x = (px + (sx + 0.5) / SS) * k
                    y = (py + (sy + 0.5) / SS) * k
                    col = None
                    if front(x, y):
                        col = cream
                        for dx, dy in dots:
                            if (x - dx) ** 2 + (y - dy) ** 2 <= 7.5 ** 2:
                                col = ink
                                break
                    elif back(x, y) and not front(x, y, gap):
                        col = clay
                    if col:
                        acc[0] += col[0]; acc[1] += col[1]; acc[2] += col[2]; acc[3] += 1
            n = SS * SS
            a = acc[3]
            if a:
                row += bytes((round(acc[0] / a), round(acc[1] / a), round(acc[2] / a), round(255 * a / n)))
            else:
                row += bytes((0, 0, 0, 0))
        rows.append(bytes(row))
    return rows


def avatar(size=400):
    """CurseForge project avatar: the logo on a dark square
    (#262624, the Moderno theme background). Lives outside the addon (assets/)."""
    bg = (38, 38, 36)
    inner = int(size * 0.78)
    mark = logo(inner)
    off = (size - inner) // 2
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            r, g, b = bg
            ly, lx = y - off, x - off
            if 0 <= ly < inner and 0 <= lx < inner:
                i = lx * 4
                pr, pg, pb, pa = mark[ly][i:i + 4]
                t = pa / 255
                r = round(pr * t + r * (1 - t))
                g = round(pg * t + g * (1 - t))
                b = round(pb * t + b * (1 - t))
            row += bytes((r, g, b, 255))
        rows.append(bytes(row))
    return rows


def write_png(path, rows):
    width, height = len(rows[0]) // 4, len(rows)
    raw = b"".join(b"\x00" + r for r in rows)

    def chunk(kind, data):
        c = kind + data
        return struct.pack(">I", len(data)) + c + struct.pack(">I", zlib.crc32(c) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    path.write_bytes(png)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    write_png(OUT / "Bubble.png", rounded(32, 10))  # bubbles and banners
    write_png(OUT / "Pill.png", rounded(16, 7))     # tags and date separator
    write_png(OUT / "BubbleDashed.png", dashed_outline(32, 10))  # border of the secret bubble
    # sender's first message: corner on the speaker's side tighter
    write_png(OUT / "BubbleTailLeft.png", corners(32, (3, 10, 10, 10)))
    write_png(OUT / "BubbleTailRight.png", corners(32, (10, 3, 10, 10)))
    # outline of the window and the input box (same radius as Bubble.png)
    write_png(OUT / "Outline.png", corners(32, (10, 10, 10, 10), outline=1))
    # chat window: larger radius than the bubbles' so the corner shows
    # even with a reduced UI scale
    write_png(OUT / "Window.png", corners(48, (16, 16, 16, 16)))
    write_png(OUT / "WindowOutline.png", corners(48, (16, 16, 16, 16), outline=1.5))
    write_png(OUT / "Grip.png", grip(16))
    write_png(OUT / "Logo.png", logo(128))   # AddOns list and options panel
    assets = OUT.parent.parent / "assets"     # outside the addon: CurseForge page
    assets.mkdir(exist_ok=True)
    write_png(assets / "curseforge-avatar.png", avatar(400))
    # Minimal theme: square corners (window, box, tabs) and nearly square (bubbles)
    write_png(OUT / "Square.png", corners(16, (0, 0, 0, 0)))
    write_png(OUT / "SquareOutline.png", corners(16, (0, 0, 0, 0), outline=1))
    write_png(OUT / "BubbleSm.png", corners(16, (4, 4, 4, 4)))
    write_png(OUT / "BubbleSmTailLeft.png", corners(16, (1, 4, 4, 4)))
    write_png(OUT / "BubbleSmTailRight.png", corners(16, (4, 1, 4, 4)))
    write_png(OUT / "BubbleSmDashed.png", dashed_outline(16, 4, dash=2))
    write_png(OUT / "PillSm.png", corners(12, (3, 3, 3, 3)))
    # Bubble style: channel-colored stripe, sheen (depth), outline and shadow
    for name, size, r, t in (("", 32, 10, 3), ("Sm", 16, 4, 3)):
        shapes = {"": (r, r, r, r), "TailLeft": (min(3, r), r, r, r) if r > 4 else (1, r, r, r),
                  "TailRight": (r, min(3, r), r, r) if r > 4 else (r, 1, r, r)}
        write_png(OUT / f"Stripe{name}Left.png", stripe(size, shapes[""], "left", t))
        write_png(OUT / f"Stripe{name}LeftTail.png", stripe(size, shapes["TailLeft"], "left", t))
        write_png(OUT / f"Stripe{name}Right.png", stripe(size, shapes[""], "right", t))
        write_png(OUT / f"Stripe{name}RightTail.png", stripe(size, shapes["TailRight"], "right", t))
        for k, radii in shapes.items():
            write_png(OUT / f"Sheen{name}{k}.png", sheen(size, radii))
            if name == "Sm":
                write_png(OUT / f"BubbleSmOutline{k}.png", corners(size, radii, outline=1))
            elif k:
                write_png(OUT / f"Outline{k}.png", corners(size, radii, outline=1))
    write_png(OUT / "BubbleShadow.png", shadow())
    write_png(OUT / "Dot.png", corners(16, (8, 8, 8, 8)))  # ends of the scroll bar
    # tabs: rounded top, flat bottom
    write_png(OUT / "Tab.png", corners(16, (6, 6, 0, 0)))
    write_png(OUT / "Chevron.png", chevron(16))  # tab overflow button
    print("ok:", ", ".join(p.name for p in sorted(OUT.glob("*.png"))))
