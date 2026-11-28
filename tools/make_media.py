#!/usr/bin/env python3
"""Gera as texturas do balão (PNG branco com cantos arredondados e alpha).

O jogo pinta a textura com SetVertexColor, então ela é branca. O recorte
9-slice é feito no jogo com SetTextureSliceMargins (margem = raio).
Sem dependências: escreve o PNG à mão com zlib.
"""
import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "ChatBubbles" / "Media"
SS = 4  # supersampling para antialias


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
    """Contorno arredondado tracejado. As bordas retas são repetidas (modo
    Tiled do 9-slice), então o período do traço divide o miolo (size - 2r)."""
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
                        # traço ao longo da borda: posição pela coordenada livre
                        along = px if cx == px else py
                        if int(along // dash) % 2 == 0:
                            hits += 1
            alpha = round(255 * hits / (SS * SS))
            row += bytes((255, 255, 255, alpha))
        rows.append(bytes(row))
    return rows


def _inside(px, py, size, radii):
    """Ponto dentro de um retângulo size x size com raio por canto
    (sup. esq., sup. dir., inf. dir., inf. esq.)."""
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
    """Forma com raio por canto. Com `outline`, só o contorno com essa
    espessura (a forma interna tem raio r - espessura)."""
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


def grip(size=16):
    """Alça de redimensionar: dois traços diagonais no canto inferior direito."""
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
    """Logo: dois balões de conversa sobrepostos (argila atrás, creme na
    frente com os três pontos de "digitando"), cores do tema Moderno.
    Desenhado em 128 px de referência e escalado para `size`."""
    k = 128.0 / size
    clay, cream, ink = (217, 119, 87), (250, 249, 245), (38, 38, 36)
    gap = 5  # recorte em volta do balão da frente (dá profundidade)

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
    """Avatar do projeto no CurseForge: a logo sobre um quadrado escuro
    (#262624, o fundo do tema Moderno). Fica fora do addon (assets/)."""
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
    write_png(OUT / "Bubble.png", rounded(32, 10))  # balões e faixas
    write_png(OUT / "Pill.png", rounded(16, 7))     # etiquetas e separador de data
    write_png(OUT / "BubbleDashed.png", dashed_outline(32, 10))  # borda do balão secreto
    # primeira mensagem do remetente: canto do lado de quem fala mais fechado
    write_png(OUT / "BubbleTailLeft.png", corners(32, (3, 10, 10, 10)))
    write_png(OUT / "BubbleTailRight.png", corners(32, (10, 3, 10, 10)))
    # contorno da janela e da caixa de digitação (mesmo raio do Bubble.png)
    write_png(OUT / "Outline.png", corners(32, (10, 10, 10, 10), outline=1))
    # janela do chat: raio maior que o dos balões para o canto aparecer
    # mesmo com a escala da interface reduzida
    write_png(OUT / "Window.png", corners(48, (16, 16, 16, 16)))
    write_png(OUT / "WindowOutline.png", corners(48, (16, 16, 16, 16), outline=1.5))
    write_png(OUT / "Grip.png", grip(16))
    write_png(OUT / "Logo.png", logo(128))   # lista de AddOns e painel de opções
    assets = OUT.parent.parent / "assets"     # fora do addon: página do CurseForge
    assets.mkdir(exist_ok=True)
    write_png(assets / "curseforge-avatar.png", avatar(400))
    # Tema EllesmereUI: cantos retos (janela, caixa, abas) e quase retos (balões)
    write_png(OUT / "Square.png", corners(16, (0, 0, 0, 0)))
    write_png(OUT / "SquareOutline.png", corners(16, (0, 0, 0, 0), outline=1))
    write_png(OUT / "BubbleSm.png", corners(16, (4, 4, 4, 4)))
    write_png(OUT / "BubbleSmTailLeft.png", corners(16, (1, 4, 4, 4)))
    write_png(OUT / "BubbleSmTailRight.png", corners(16, (4, 1, 4, 4)))
    write_png(OUT / "BubbleSmDashed.png", dashed_outline(16, 4, dash=2))
    write_png(OUT / "PillSm.png", corners(12, (3, 3, 3, 3)))
    write_png(OUT / "Dot.png", corners(16, (8, 8, 8, 8)))  # pontas da barra de rolagem
    # abas: topo arredondado, base reta
    write_png(OUT / "Tab.png", corners(16, (6, 6, 0, 0)))
    print("ok:", ", ".join(p.name for p in sorted(OUT.glob("*.png"))))
