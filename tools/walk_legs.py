#!/usr/bin/env python3
"""Caminhada desenhada por código: corpo, cabeça e rabo do Gemini; pernas calculadas.

O Gemini acerta a aparência da gata, mas não a sequência das patas. Aqui as pernas saem
de uma passada de gato de verdade (sequência lateral):

    traseira de perto → dianteira de perto → traseira de longe → dianteira de longe

cada uma começando um quarto de ciclo depois da anterior. Cada pata fica no chão por
DUTY do ciclo, andando para trás em linha reta (a gata anda "no lugar"), e no resto do
ciclo levanta e volta para a frente. A perna é uma linha do quadril até a pata, que dobra
quando a pata sobe (a traseira dobra para trás no jarrete, a dianteira para a frente no
pulso). Pernas de longe em cinza, atrás do corpo; pernas de perto em branco, na frente.

Velocidade sem a pata escorregar no chão (o app desenha com escala SCREEN_SCALE):
    pontos por segundo = STRIDE * SCREEN_SCALE / (DUTY * FRAMES * FRAME_SECONDS)
"""
import math

import numpy as np
from PIL import Image

FRAMES = 12           # quadros por ciclo
FRAME_SECONDS = 0.065  # tempo de cada quadro no app (Cat.swift usa o mesmo valor)
SCREEN_SCALE = 2       # escala do sprite na tela (CatView)
DUTY = 0.62            # fração do ciclo em que cada pata está no chão
STRIDE = 14            # quanto a pata anda para trás no chão, em pixels do sprite

SOURCE = ("andando_passada_longa.jpeg", 8, 0, 0.265)  # arquivo, quadros, quadro usado, escala
CUT = 21               # última linha do corpo que fica; abaixo disso, só as pernas desenhadas
GROUND = 30            # linha da sola das patas

NEAR = np.array([246, 241, 233])
NEAR_SHADE = np.array([214, 203, 196])
FAR = np.array([190, 180, 177])
FAR_SHADE = np.array([160, 149, 146])
SEPARATOR = np.array([125, 110, 104])  # linha entre perna de perto e o que está atrás dela

# coxa e peito (elipses na cor do pelo) para o corpo não terminar numa linha reta: (centro x, y, raio x, y)
HAUNCH = (10.5, 20.5, 4.5, 3.2)
CHEST = (31.0, 19.5, 3.6, 3.0)

# (nome, quadril x, quadril y, pata neutra x, fase, de perto?, traseira?, raio em cima, raio embaixo)
LEGS = [
    ("traseira de perto", 9.5, 20.0, 11.0, 0.00, True, True, 2.4, 1.4),
    ("dianteira de perto", 30.0, 19.0, 31.0, 0.25, True, False, 2.0, 1.4),
    ("traseira de longe", 12.5, 20.0, 13.5, 0.50, False, True, 2.2, 1.3),
    ("dianteira de longe", 27.0, 19.0, 28.0, 0.75, False, False, 1.8, 1.3),
]


def smooth(t):
    return t * t * (3 - 2 * t)


def paw_at(t, neutral_x):
    """Posição da pata (x, altura acima do chão) e quanto ela está levantada (0 a 1)."""
    t %= 1.0
    if t < DUTY:  # no chão: anda para trás de +STRIDE/2 a -STRIDE/2
        u = t / DUTY
        return neutral_x + STRIDE / 2 - STRIDE * u, 0.0, 0.0
    u = (t - DUTY) / (1 - DUTY)  # no ar: volta para a frente, sobe e desce
    lift = math.sin(math.pi * u)
    return neutral_x - STRIDE / 2 + STRIDE * smooth(u), 2.8 * lift, lift


def leg_mask(shape, hip, paw, lift, hind, r_top, r_bottom):
    """Pixels da perna: quadril → joelho/jarrete → pata, com espessura que afina."""
    h, w = shape
    hx, hy = hip
    px, py = paw
    mx, my = (hx + px) / 2, (hy + py) / 2
    dx, dy = px - hx, py - hy
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length          # perpendicular
    if nx > 0:
        nx, ny = -nx, -ny                        # aponta para trás (x negativo)
    bend = (0.6 + 1.6 * lift) if hind else -(0.6 + 2.4 * lift)
    jx, jy = mx + nx * bend, my + ny * bend
    pts = []
    for (ax, ay, ra), (bx, by, rb) in (((hx, hy, r_top), (jx, jy, (r_top + r_bottom) / 2)),
                                        ((jx, jy, (r_top + r_bottom) / 2), (px, py, r_bottom))):
        for s in np.linspace(0, 1, 24):
            pts.append((ax + (bx - ax) * s, ay + (by - ay) * s, ra + (rb - ra) * s))
    yy, xx = np.mgrid[0:h, 0:w]
    m = np.zeros(shape, bool)
    for cx, cy, r in pts:
        m |= (xx + 0.5 - cx) ** 2 + (yy + 0.5 - cy) ** 2 <= r * r
    # pata: um pixel a mais para a frente na sola
    foot_y = int(math.floor(py - 0.01))
    for fx in range(int(round(px - 1.4)), int(round(px + 2.2))):
        if 0 <= foot_y < h and 0 <= fx < w:
            m[foot_y, fx] = True
    return m


def body(path_of, background, shrink, drop_specks):
    """Corpo do quadro escolhido, reduzido, cortado abaixo da barriga."""
    f, n, i, scale = SOURCE
    rgb = np.asarray(Image.open(path_of(f)).convert("RGB")).astype(float)
    cat = ~background(rgb)
    ys = np.where(cat.any(axis=1))[0]
    y0, y1 = ys.min(), ys.max() + 1
    cell = rgb.shape[1] // n
    small, mask = shrink(rgb[y0:y1, i * cell:(i + 1) * cell], cat[y0:y1, i * cell:(i + 1) * cell], scale)
    mask = drop_specks(mask)
    mask[CUT + 1:] = False
    return small.astype(float), mask


def frames(path_of, background, shrink, drop_specks, with_outline):
    src_rgb, src_mask = body(path_of, background, shrink, drop_specks)
    h, w = src_mask.shape
    h = max(h, GROUND + 2)
    out = []
    for k in range(FRAMES):
        t = k / FRAMES
        rgb = np.zeros((h, w, 3))
        mask = np.zeros((h, w), bool)
        near_any = np.zeros((h, w), bool)
        layers = {}
        for name, hx, hy, nx0, phase, near, hind, rt, rb in LEGS:
            px, up, lift = paw_at(t - phase, nx0)
            m = leg_mask((h, w), (hx, hy), (px, GROUND + 1 - up), lift, hind, rt, rb)
            layers[name] = (m, near, hind)
        # 1) pernas de longe, atrás do corpo
        for name, (m, near, hind) in layers.items():
            if not near:
                rgb[m] = FAR
                rgb[m & ~np.roll(m, 1, axis=1)] = FAR_SHADE  # borda de trás sombreada
                mask |= m
        # 2) corpo
        bh = src_mask.shape[0]
        rgb[:bh][src_mask] = src_rgb[src_mask]
        mask[:bh] |= src_mask
        body_mask = np.zeros((h, w), bool)
        body_mask[:bh] = src_mask
        # coxa e peito, por cima do corpo
        yy, xx = np.mgrid[0:h, 0:w]
        for cx, cy, rx, ry in (HAUNCH, CHEST):
            e = ((xx + 0.5 - cx) / rx) ** 2 + ((yy + 0.5 - cy) / ry) ** 2 <= 1
            e &= yy > CUT - 3
            rgb[e & ((yy > CUT) | ~body_mask)] = NEAR
            low = e & ~np.roll(e, -1, axis=0) & (yy > CUT)
            rgb[low] = NEAR_SHADE
            mask |= e
            body_mask |= e
        # 3) pernas de perto, na frente
        for name, (m, near, hind) in layers.items():
            if near:
                behind = mask & ~body_mask       # o que já tem ali e não é corpo (perna de longe)
                rgb[m] = NEAR
                rgb[m & ~np.roll(m, 1, axis=1) & (np.arange(h)[:, None] > CUT)] = NEAR_SHADE
                ring = (np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)) & ~m
                sep = ring & behind & ~near_any
                rgb[sep] = SEPARATOR
                mask |= m
                near_any |= m
        out.append(with_outline(rgb.astype(int), mask))
    return out


def walk_speed():
    """Pontos por segundo em que a gata deve andar para a pata não escorregar."""
    return STRIDE * SCREEN_SCALE / (DUTY * FRAMES * FRAME_SECONDS)
