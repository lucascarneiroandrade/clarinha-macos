#!/usr/bin/env python3
"""Gera Sources/Clarinha/Sprites.swift a partir de formas geométricas.

Cada pose é montada com elipses, cápsulas (traços grossos), triângulos e um rabo
(sequência de cápsulas). Depois o script rasteriza em 48x48, acrescenta o contorno
e escreve os sprites como texto, um caractere por pixel.

Uso:  python3 tools/gen_sprites.py
"""
import math
import os

W, H = 48, 48
OUT = os.path.join(os.path.dirname(__file__), "..", "Sources", "Clarinha", "Sprites.swift")


# ----------------------------------------------------------------------------- formas

def ellipse(cx, cy, rx, ry):
    return lambda x, y: ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1


def capsule(ax, ay, bx, by, r):
    def inside(x, y):
        dx, dy = bx - ax, by - ay
        t = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy or 1)))
        return math.hypot(x - (ax + t * dx), y - (ay + t * dy)) <= r
    return inside


def poly(points):
    def inside(x, y):
        hit = False
        n = len(points)
        for i in range(n):
            x1, y1 = points[i]
            x2, y2 = points[(i + 1) % n]
            if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
                hit = not hit
        return hit
    return inside


class Canvas:
    def __init__(self):
        self.px = [[None] * W for _ in range(H)]
        self.whiskers = []

    def whisker(self, x, y):
        """Pixel de bigode: aplicado depois do contorno, só onde está vazio."""
        self.whiskers.append((x, y))

    def fill(self, inside, color):
        for y in range(H):
            for x in range(W):
                cx, cy = x + 0.5, y + 0.5
                if inside(cx, cy):
                    self.px[y][x] = color(cx, cy) if callable(color) else color

    def put(self, x, y, c):
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = c

    def limb(self, ax, ay, bx, by, r, color="W"):
        """Pata com contorno próprio, para aparecer na frente do corpo branco."""
        self.fill(capsule(ax, ay, bx, by, r + 1), "K")
        self.fill(capsule(ax, ay, bx, by, r), color)

    def tail(self, pts, r0, r1, base_color="C", color="D", base_fraction=0.22):
        n = len(pts) - 1
        for i in range(n):
            r = r0 + (r1 - r0) * i / max(1, n - 1)
            c = base_color if i / n < base_fraction else color
            self.fill(capsule(*pts[i], *pts[i + 1], r), c)

    def finish(self):
        """Contorno de 1 pixel em volta de tudo, corta linhas vazias do topo."""
        out = [row[:] for row in self.px]
        for y in range(H):
            for x in range(W):
                if self.px[y][x] is None:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < W and 0 <= ny < H and self.px[ny][nx] not in (None, "K"):
                            out[y][x] = "K"
                            break
        for x, y in self.whiskers:
            if 0 <= x < W and 0 <= y < H and out[y][x] is None:
                out[y][x] = "G"
        rows = ["".join(c or "." for c in row) for row in out]
        while rows and set(rows[0]) == {"."}:
            rows.pop(0)
        return rows


# ----------------------------------------------------------------------------- partes

def shaded(cy, ry, k=0.45, base="W"):
    """Branco com sombra na parte de baixo."""
    return lambda x, y: "S" if y > cy + ry * k else base


def head_side(c, hx, hy, eyes=True, tongue=False):
    """Cabeça redonda de gata, de 3/4, olhando para a direita; centro em (hx, hy).

    Quase toda branca: café com leite só em volta dos olhos e no alto da cabeça,
    com a faixa branca no meio da testa.
    """
    def P(x, y):
        return (hx + x, hy + y)

    # orelhas grandes, de base larga: a de trás escura, a da frente rosada por dentro
    c.fill(poly([P(-6.6, -1.8), P(-5.4, -11.8), P(-0.8, -5.4)]), "D")
    c.fill(poly([P(-0.6, -5.8), P(4.8, -12.4), P(6.9, -2)]), "W")
    c.fill(poly([P(0.9, -5.4), P(4.5, -10), P(5.7, -3)]), "P")

    def color(x, y):
        lx, ly = x - hx, y - hy
        if abs(lx - 0.6) < 1.1:                                  # faixa branca na testa
            return "W"
        around_far = ((lx + 3.2) / 2.6) ** 2 + ((ly + 1.2) / 2.8) ** 2 <= 1
        around_near = ((lx - 3.2) / 2.6) ** 2 + ((ly + 1.4) / 2.8) ** 2 <= 1
        if ly < 0.6 and (around_far or around_near or ly < -4.6):
            return "C"
        return "W"

    c.fill(ellipse(hx, hy, 7.2, 6.4), color)

    def px(lx, ly, col):
        c.put(int(hx + lx), int(hy + ly), col)

    if eyes:
        # olho da frente: 3x2, pupila em fenda; olho de trás menor
        for lx in (2, 3, 4):
            for ly in (-1, 0):
                px(lx, ly, "K" if lx == 3 else "E")
        px(-4, -1, "E"); px(-3, -1, "E"); px(-4, 0, "E"); px(-3, 0, "K")
    else:
        for lx in (2, 3, 4, -4, -3):
            px(lx, 0, "K")
    px(5, 1, "N"); px(6, 1, "N")
    px(5, 3, "K")
    if tongue:
        px(5, 4, "P"); px(6, 4, "P")
    # bigodes (desenhados por fora do contorno)
    for lx, ly in ((8, 2), (9, 2), (10, 1), (8, 3), (9, 4), (10, 5)):
        c.whisker(int(hx + lx), int(hy + ly))


STAND_LEGS = {
    "far_back": ((15.5, 34), (16, 45.5)), "far_front": ((30.5, 33), (31, 45.5)),
    "near_back": ((12.5, 34), (12, 45.5)), "near_front": ((33.5, 33), (34, 45.5)),
}
WALK_A = {
    "far_back": ((15.5, 34), (19, 45.5)), "far_front": ((30.5, 33), (27.5, 45.5)),
    "near_back": ((12.5, 34), (9, 45.5)), "near_front": ((33.5, 33), (37, 45.5)),
}
WALK_B = {
    "far_back": ((15.5, 34), (12, 45.5)), "far_front": ((30.5, 33), (34, 45.5)),
    "near_back": ((12.5, 34), (16, 45.5)), "near_front": ((33.5, 33), (30.5, 45.5)),
}
FALL_LEGS = {
    "far_back": ((15.5, 34), (9.5, 42)), "far_front": ((30.5, 33), (36.5, 42)),
    "near_back": ((12.5, 34), (5.5, 40)), "near_front": ((33.5, 33), (41, 39.5)),
}
TAIL_UP = [(10.5, 30.5), (7, 28), (5.5, 23), (6.5, 17), (9, 13), (8.5, 10)]


def cat_side(legs=STAND_LEGS, tail=TAIL_UP, dy=0, eyes=True):
    """Gata de perfil em pé. `dy` abaixa corpo e cabeça (agachada)."""
    c = Canvas()

    def seg(k):
        (ax, ay), (bx, by) = legs[k]
        return ax, ay + dy, bx, by  # o pé fica no chão

    c.tail([(x, y + dy) for x, y in tail], 1.6, 1.1, base_fraction=0.12)
    for k in ("far_back", "far_front"):
        c.fill(capsule(*seg(k), 1.25), "S")

    body_cy = 32.5 + dy
    body = ellipse(22, body_cy, 12, 5.3)
    hip = ellipse(15, 30 + dy, 4.5, 3.2)
    c.fill(body, lambda x, y: "C" if hip(x, y) else shaded(body_cy, 5.3, 0.5)(x, y))
    c.fill(ellipse(32, 28.5 + dy, 4, 4.2), "W")                           # pescoço

    for k in ("near_back", "near_front"):
        c.fill(capsule(*seg(k), 1.35), "W")

    head_side(c, 37, 22.5 + dy, eyes)
    return c.finish()


def cat_sit(eyes=True, lick=0):
    """Sentada de perfil. lick: 0 = não, 1 = lambendo (língua), 2 = lambendo (sem língua)."""
    c = Canvas()
    c.tail([(19, 44.8), (13, 45.5), (7, 45.5), (3.5, 44), (2.5, 41)], 1.5, 1.2, base_fraction=0.1)

    body = ellipse(25.5, 37, 8, 9)
    hip = ellipse(21, 37.5, 4.2, 4.5)
    c.fill(body, lambda x, y: "C" if hip(x, y) else ("S" if x < 22 and y > 42 else "W"))
    c.fill(ellipse(31, 31.5, 4.5, 7.5), "W")                               # peito
    c.fill(capsule(25, 45.6, 30.5, 45.6, 1.3), "W")                        # pata de trás

    if lick:
        head_side(c, 32, 21.5, eyes=False)
        tip = (38.5, 27) if lick == 1 else (38, 28)
        c.limb(33.5, 37, *tip, 1.4)                                         # pata levantada
        if lick == 1:
            c.put(37, 25, "P"); c.put(38, 25, "P")
    else:
        c.limb(34, 37.5, 34.3, 45.5, 1.4)                                   # pata da frente
        c.limb(31, 38.5, 31, 45.5, 1.3, "S")                                # outra pata da frente
        head_side(c, 33, 19.5, eyes)
    return c.finish()


def cat_stretch():
    c = Canvas()
    c.tail([(10, 27), (7, 21), (6, 15), (8, 10), (7.5, 7)], 1.6, 1.1, base_fraction=0.12)
    c.fill(capsule(16, 33, 16.5, 45.5, 1.25), "S")
    c.fill(capsule(30, 41, 40, 45.8, 1.25), "S")
    body = capsule(14, 30, 30, 38, 5.3)
    hip = ellipse(13.5, 28.5, 4, 3.2)
    c.fill(body, lambda x, y: "C" if hip(x, y) else ("S" if y > 0.5 * x + 27 else "W"))
    c.fill(capsule(13, 33, 12.5, 45.5, 1.35), "W")
    c.fill(capsule(31, 40, 43, 45.5, 1.35), "W")
    head_side(c, 37, 37.5, eyes=False)
    return c.finish()


def cat_hang():
    """De frente, pendurada pelo cangote."""
    c = Canvas()
    c.tail([(24, 36), (24.5, 41), (24, 46.3)], 1.4, 1.2, base_fraction=0)
    c.fill(ellipse(24, 28, 6.5, 9.5), lambda x, y: "S" if abs(x - 24) > 4.8 and y > 25 else "W")
    c.fill(ellipse(28.5, 34, 2.6, 2.6), "C")                               # mancha do quadril
    for x0 in (20, 28):
        c.limb(x0, 36, x0, 42.5, 1.4)                                       # patas de trás
        c.put(int(x0), 43, "P")
    for x0, x1 in ((18.5, 18), (29.5, 30)):
        c.limb(x0, 21, x1, 33, 1.4)                                         # patas da frente
        c.put(int(x1), 33, "P")

    for s in (1, -1):  # orelhas grandes, brancas por fora, rosadas por dentro
        def m(x, y, s=s):
            return (24 + s * (x - 24), y)
        c.fill(poly([m(15.6, 9), m(16.2, 0.5), m(22, 5)]), "W")
        c.fill(poly([m(17, 7.6), m(17.2, 2.6), m(20.6, 5.4)]), "P")

    def face(x, y):
        if abs(x - 24) < 1.2 or y > 11.6:
            return "W"
        eyes = min(abs(x - 20.5), abs(x - 27.5)) < 2.6 and y > 7.8
        return "C" if eyes or y < 6.8 else "W"
    c.fill(ellipse(24, 11, 8.5, 7), face)
    for ex in (19, 26):
        for dx in range(3):
            for dy in (10, 11):
                c.put(ex + dx, dy, "K" if dx == 1 else "E")
    c.put(23, 13, "N"); c.put(24, 13, "N")
    c.put(23, 15, "K"); c.put(24, 15, "K")
    for x, y in ((14, 13), (13, 13), (12, 12), (14, 15), (13, 16), (12, 17)):
        c.whisker(x, y); c.whisker(47 - x, y)
    return c.finish()


def cat_sleep():
    """Enroladinha, com o rabo na frente (como nas fotos)."""
    c = Canvas()
    body = ellipse(22, 40, 15, 6.5)
    hip = ellipse(12.5, 37.5, 4.5, 3.2)
    c.fill(body, lambda x, y: "C" if hip(x, y) else shaded(40, 6.5, 0.4)(x, y))

    c.fill(poly([(30.5, 37), (32, 29.5), (35.5, 34.5)]), "D")
    c.fill(poly([(35.5, 34.5), (39.5, 28.8), (41.4, 35.5)]), "W")
    c.fill(poly([(36.9, 34.4), (39.4, 31), (40.4, 35)]), "P")

    def face(x, y):
        if abs(x - 37.5) < 1 or y > 41:
            return "W"
        return "C" if y < 36.5 or min(abs(x - 34.5), abs(x - 39.5)) < 2 else "W"
    c.fill(ellipse(36.5, 39.5, 6.5, 5), face)
    for x in (33, 34, 35, 39, 40):
        c.put(x, 40, "K")
    c.put(42, 41, "N"); c.put(43, 41, "N")
    for x, y in ((44, 42), (45, 42), (46, 41), (44, 43), (45, 44), (46, 45)):
        c.whisker(x, y)

    c.tail([(8, 41), (12, 45), (20, 46.2), (28, 45.8), (34, 44.5)], 1.5, 1.3, base_fraction=0.1)
    return c.finish()


def head_front(c, hx, hy, angle=0.0, eyes=True, ring=False):
    """Cabeça de frente, centro em (hx, hy), girada `angle` graus (0 = orelhas para cima)."""
    t = math.radians(angle)
    cos, sin = math.cos(t), math.sin(t)

    def local(x, y):  # ponto da tela -> coordenadas da cabeça
        dx, dy = x - hx, y - hy
        return dx * cos + dy * sin, -dx * sin + dy * cos

    def world(lx, ly):
        return int(hx + lx * cos - ly * sin), int(hy + lx * sin + ly * cos)

    ears = []
    for s_ in (1, -1):
        ears.append((poly([(s_ * -8.4, -2), (s_ * -7.8, -10.5), (s_ * -2, -6)]),
                     poly([(s_ * -7, -3.4), (s_ * -6.8, -8.4), (s_ * -3.4, -5.6)])))
    head = ellipse(0, 0, 8.5, 7)
    head_ring = ellipse(0, 0, 9.5, 8)

    def face(lx, ly):
        if abs(lx) < 1.2 or ly > 0.6:
            return "W"
        near_eye = min(abs(lx + 3.5), abs(lx - 3.5)) < 2.6 and ly > -3.2
        return "C" if near_eye or ly < -4.2 else "W"

    def color(x, y):
        lx, ly = local(x, y)
        if head(lx, ly):
            return face(lx, ly)
        for outer, inner in ears:
            if inner(lx, ly):
                return "P"
            if outer(lx, ly):
                return "W"
        if ring and head_ring(lx, ly):
            return "K"
        return None

    for y in range(H):
        for x in range(W):
            col = color(x + 0.5, y + 0.5)
            if col:
                c.px[y][x] = col

    for ex in (-5, 2):
        for dx in range(3):
            if eyes:
                for dy in (-1, 0):
                    c.put(*world(ex + dx + 0.5, dy + 0.5), "K" if dx == 1 else "E")
            else:
                c.put(*world(ex + dx + 0.5, 0.5), "K")
    c.put(*world(-0.5, 2.5), "N"); c.put(*world(0.5, 2.5), "N")
    c.put(*world(0.5, 4.5), "K")
    for lx, ly in ((10, 2), (11, 2), (12, 1), (10, 4), (11, 5), (12, 6)):
        c.whisker(*world(lx + 0.5, ly + 0.5)); c.whisker(*world(-lx + 0.5, ly + 0.5))


def cat_belly_up():
    """Deitada de barriga pra cima: as quatro patinhas dobradas no ar, cabeça de lado no chão."""
    c = Canvas()
    c.tail([(8, 43.5), (5, 45), (2.5, 44.6)], 1.4, 1.2, base_fraction=0)
    # patas de longe (sombreadas)
    for x0 in (16, 23):
        c.fill(capsule(x0, 40, x0 + 0.3, 33, 1.2), "S")
        c.fill(capsule(x0 + 0.3, 33, x0 + 2.2, 31.8, 1.1), "S")
    # patas de perto, com contorno próprio para se separar das de longe
    for x0 in (10.5, 28.5):
        c.limb(x0, 40, x0 + 0.3, 31.5, 1.3)
        c.limb(x0 + 0.3, 31.5, x0 + 2.6, 30.2, 1.2)
        c.put(int(x0 + 3), 29, "P"); c.put(int(x0 + 4), 30, "P")

    # corpo por cima da base das patas
    body = ellipse(20, 42, 12, 4.6)
    hip = ellipse(12, 43.8, 2.6, 1.7)
    c.fill(body, lambda x, y: "C" if hip(x, y) else ("S" if y > 44.4 else "W"))

    head_side(c, 37.5, 38.5)
    return c.finish()


# ----------------------------------------------------------------------------- saída

TAIL_LOW_A = [(11, 34), (6, 32), (3, 27), (3, 22)]
TAIL_LOW_B = [(11, 34), (7, 30), (7.5, 25), (10.5, 21)]

SPRITES = [
    ("stand", "Em pé", cat_side()),
    ("walkA", "Andando (passo 1)", cat_side(WALK_A)),
    ("walkB", "Andando (passo 2)", cat_side(WALK_B)),
    ("sit", "Sentada", cat_sit()),
    ("lickA", "Lambendo a pata (língua para fora)", cat_sit(lick=1)),
    ("lickB", "Lambendo a pata (língua para dentro)", cat_sit(lick=2)),
    ("purr", "Ronronando: sentada de olhos fechados", cat_sit(eyes=False)),
    ("stretch", "Espreguiçando", cat_stretch()),
    ("crouchA", "Caçando, agachada (rabo para um lado)", cat_side(tail=TAIL_LOW_A, dy=4)),
    ("crouchB", "Caçando, agachada (rabo para o outro)", cat_side(tail=TAIL_LOW_B, dy=4)),
    ("fall", "Caindo ou pulando: patas abertas", cat_side(FALL_LEGS)),
    ("hang", "Pendurada pelo cangote enquanto você arrasta", cat_hang()),
    ("sleep", "Dormindo enroladinha", cat_sleep()),
    ("bellyUp", "Deitada de barriga pra cima", cat_belly_up()),
]


def main():
    lines = [
        "import AppKit",
        "",
        "// ARQUIVO GERADO por tools/gen_sprites.py: edite o script, não este arquivo.",
        "",
        f"/// Sprites em pixel art ({W}x{H}), um caractere por pixel (legenda em `Palette`).",
        "/// Todos olham para a direita; o topo vazio já vem cortado, e o desenho é alinhado pela base.",
        "enum Sprites {",
        f"    static let width = {W}",
        f"    static let canvasHeight = {H}",
        "",
    ]
    for name, doc, rows in SPRITES:
        assert all(len(r) == W for r in rows), name
        lines.append(f"    /// {doc}")
        lines.append(f"    static let {name}: [String] = [")
        lines += [f'        "{r}",' for r in rows]
        lines.append("    ]")
        lines.append("")
    names = ", ".join(f'("{n}", {n})' for n, _, _ in SPRITES)
    lines += [
        "    /// Versão de olhos fechados de um sprite.",
        "    static func closed(_ s: [String]) -> [String] {",
        '        s.map { $0.replacingOccurrences(of: "E", with: "K") }',
        "    }",
        "",
        "    static let blink = closed(stand)",
        "    static let sitBlink = closed(sit)",
        "",
        "    /// Todos os sprites com nome, para a pré-visualização.",
        f"    static let all: [(String, [String])] = [{names}]",
        "}",
        "",
    ]
    with open(OUT, "w") as f:
        f.write("\n".join(lines))
    print(f"{len(SPRITES)} sprites escritos em {os.path.normpath(OUT)}")


if __name__ == "__main__":
    main()
