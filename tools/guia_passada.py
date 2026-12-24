#!/usr/bin/env python3
"""Guia visual da passada para mandar ao Gemini junto com o prompt.

Silhuetas simples de gato andando, 8 quadros numa linha (1344x756, mesmo formato das imagens
do Gemini), com as pernas na posição certa de uma caminhada de gato (sequência lateral,
mesmo modelo de tools/walk_legs.py). Pernas de perto brancas, de longe cinza escuro, corpo
cinza claro. O Gemini redesenha a Clarinha por cima, seguindo as pernas.

Uso:  python3 tools/guia_passada.py   → assets/guia_passada.png
"""
import math
import os

from PIL import Image, ImageDraw

import walk_legs as wl

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "assets", "guia_passada.png")

N = 8
W, H = 1344, 756
CELL = W // N
SS = 4                 # desenha 4x maior e reduz (bordas suaves)
K = 3.6                # pixels do guia por pixel do sprite
GROUND_Y = 440         # chão, como nas imagens do Gemini

BODY = (205, 205, 205)
NEAR = (255, 255, 255)
FAR = (120, 120, 120)


SOURCE = "andando_passada_longa.jpeg"   # corpo de verdade (quadro 1 desta imagem)
SOURCE_SCALE = 0.265                     # escala em que walk_legs mede o sprite
BELLY_CUT = 22                           # linha do sprite onde o corpo é cortado
OUTLINE = (58, 44, 41)
NEAR = (246, 241, 233)
FAR = (165, 155, 152)


def ik(a, b, l1, l2, forward):
    """Articulação do meio de dois ossos de a até b; forward=True dobra para a frente (x maior)."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    d = min(math.hypot(dx, dy), (l1 + l2) * 0.999)
    base = math.atan2(dy, dx)
    ang = math.acos(max(-1, min(1, (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d))))
    c1 = (a[0] + l1 * math.cos(base + ang), a[1] + l1 * math.sin(base + ang))
    c2 = (a[0] + l1 * math.cos(base - ang), a[1] + l1 * math.sin(base - ang))
    return max(c1, c2) if forward else min(c1, c2)


def tilt(t, phase, stance_from, stance_to, swing_extra):
    """Ângulo (graus) do osso de baixo ao longo do ciclo: varia no apoio e dobra mais no ar."""
    u = (t - phase) % 1.0
    if u < wl.DUTY:
        return stance_from + (stance_to - stance_from) * (u / wl.DUTY)
    v = (u - wl.DUTY) / (1 - wl.DUTY)
    return stance_to + (stance_from - stance_to) * v + swing_extra * math.sin(math.pi * v ** 0.75)


# A articulação de cima fica dentro do corpo (como num gato de verdade): só aparece a perna
# abaixo da barriga, e o joelho/cotovelo não precisa dobrar tanto.
HIP_DY = -3.0
HIND_FOOT = 3.6    # metatarso (jarrete → dedos)
FRONT_FOOT = 1.8   # metacarpo (pulso → dedos)


def leg_joints(t, hx, hy, nx0, phase, hind):
    """Pontos da perna, de cima para baixo.

    Traseira: quadril → joelho (para a frente) → jarrete (para trás) → dedos.
    Dianteira: ombro → cotovelo (para trás) → pulso → dedos; no ar o pulso dobra e a pata
    se recolhe para trás.
    """
    px, up, _ = wl.paw_at(t - phase, nx0)
    paw = (px, wl.GROUND + 1 - up)
    if hind:
        # >0: jarrete atrás da pata (pata pousando); <0: jarrete à frente (empurrando, perna esticada
        # para trás, e no ar, com a pata recolhida)
        a = math.radians(tilt(t, phase, 18, -30, -35))
        hock = (paw[0] - HIND_FOOT * math.sin(a), paw[1] - HIND_FOOT * math.cos(a))
        l = HIND_REACH / 2
        knee = ik((hx, hy), hock, l * 0.95, l * 1.05, forward=True)
        return [(hx, hy), knee, hock, paw]
    c = math.radians(tilt(t, phase, -12, 30, 85))          # >0: pata atrás do pulso (dobrado)
    wrist = (paw[0] + FRONT_FOOT * math.sin(c), paw[1] - FRONT_FOOT * math.cos(c))
    l = FRONT_REACH / 2
    elbow = ik((hx, hy), wrist, l * 0.9, l * 1.1, forward=False)
    return [(hx, hy), elbow, wrist, paw]


def _reach(hind):
    """Comprimento dos dois ossos de cima: o bastante para a perna esticada alcançar a pata."""
    best = 0
    for name, hx, hy, nx0, phase, near, h, rt, rb in wl.LEGS:
        if h != hind:
            continue
        for i in range(64):
            t = i / 64
            px, up, _ = wl.paw_at(t - phase, nx0)
            paw = (px, wl.GROUND + 1 - up)
            if hind:
                a = math.radians(tilt(t, phase, 18, -30, -35))
                j = (paw[0] - HIND_FOOT * math.sin(a), paw[1] - HIND_FOOT * math.cos(a))
            else:
                c = math.radians(tilt(t, phase, -12, 30, 85))
                j = (paw[0] + FRONT_FOOT * math.sin(c), paw[1] - FRONT_FOOT * math.cos(c))
            best = max(best, math.hypot(j[0] - hx, j[1] - (hy + HIP_DY)))
    return best / 0.97


HIND_REACH = _reach(True)
FRONT_REACH = _reach(False)


def main():
    import numpy as np
    from import_art import background

    src = Image.open(os.path.join(ROOT, "assets", "gemini", SOURCE)).convert("RGB")
    rgb = np.asarray(src).astype(float)
    cat = ~background(rgb)
    ys = np.where(cat.any(axis=1))[0]
    y0 = ys.min()
    cell = rgb.shape[1] // 8
    k = 1 / SOURCE_SCALE                  # pixels da imagem por pixel do sprite
    cut = int(y0 + BELLY_CUT * k)
    body = np.zeros((*cat.shape, 4), np.uint8)
    body[..., :3] = np.asarray(src)
    body[..., 3] = cat * 255
    body[cut:] = 0
    body = Image.fromarray(body[:, :cell]).crop((0, 0, cell, H))

    img = Image.new("RGB", (W, H), (0, 0, 0))
    for f in range(N):
        t = f / N
        ox = f * CELL
        layer_far = Image.new("RGBA", (CELL * SS, H * SS), (0, 0, 0, 0))
        layer_near = Image.new("RGBA", (CELL * SS, H * SS), (0, 0, 0, 0))

        def P(x, y):
            return (x * k * SS, (y0 + y * k) * SS)

        def leg(d, col, grow, hx, hy, nx0, phase, hind, rt, rb):
            pts = leg_joints(t, hx, hy, nx0, phase, hind)
            radii = [rt * 1.15, rt * 0.85, rb * 0.95, rb * 0.8] if hind else [rt, rt * 0.8, rb, rb * 0.85]
            for (a, ra), (b, rb2) in zip(zip(pts, radii), zip(pts[1:], radii[1:])):
                for s in range(41):
                    u = s / 40
                    cx, cy = P(a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u)
                    r = (ra + (rb2 - ra) * u) * k * SS + grow
                    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col)
            px, py = pts[-1]
            on_ground = py > wl.GROUND + 0.8
            cx, cy = P(px + (0.6 if on_ground else 0), py - 0.8)
            rx = (1.9 if on_ground else 1.2) * k * SS + grow
            ry = (0.85 if on_ground else 1.1) * k * SS + grow
            d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=col)

        for layer, want_near, col in ((layer_far, False, FAR), (layer_near, True, NEAR)):
            d = ImageDraw.Draw(layer)
            legs = [l for l in wl.LEGS if l[5] == want_near]
            for grow, c in ((1.2 * SS, OUTLINE), (0, col)):   # contorno escuro, depois a perna
                for name, hx, hy, nx0, phase, near, hind, rt, rb in legs:
                    leg(d, c, grow, hx, hy + HIP_DY, nx0, phase, hind, rt, rb)

        hide = int((y0 + (BELLY_CUT - 1.5) * k) * SS)   # o que fica acima disso está dentro do corpo
        for layer in (layer_far, layer_near):
            layer.paste((0, 0, 0, 0), (0, 0, CELL * SS, hide))
        frame = Image.new("RGBA", (CELL, H), (0, 0, 0, 255))
        frame.alpha_composite(layer_far.resize((CELL, H), Image.LANCZOS))
        frame.alpha_composite(body)
        frame.alpha_composite(layer_near.resize((CELL, H), Image.LANCZOS))
        img.paste(frame.convert("RGB"), (ox, 0))

    img.save(OUT)
    print("escrito em", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
