#!/usr/bin/env python3
"""Converte as pixel arts do Gemini (assets/gemini/) nos sprites do app.

Para cada imagem em POSES: recorta o fundo preto, divide a imagem em N faixas iguais
(uma por quadro, preservando a posição da gata entre os quadros), reduz com uma escala
própria (as imagens vêm em escalas diferentes; a escala iguala o tamanho da cabeça),
põe um contorno escuro e escreve Sources/Clarinha/ArtSprites.swift com uma paleta única.

Uso:  python3 tools/import_art.py
"""
import os
import string
from collections import deque

import numpy as np
from PIL import Image


ROOT = os.path.join(os.path.dirname(__file__), "..")
ASSETS = os.path.join(ROOT, "assets", "gemini")
OUT = os.path.join(ROOT, "Sources", "Clarinha", "ArtSprites.swift")

# (nome no Swift, arquivo, nº de quadros, escala, região dos olhos para gerar a piscada, descrição)
# As escalas igualam o tamanho da cabeça (~14-15 pixels de largura) em todas as poses: cada imagem
# do Gemini vem numa escala diferente. Confira com uma folha lado a lado ao trocar uma imagem.
# Arquivo como (arquivo, faixas, primeira, quantas): usa só algumas faixas da imagem (nº de quadros = quantas).
# Com mais de um quadro, cada um vira <nome>0, <nome>1...  Com região dos olhos, gera também <nome>Blink.
# Região dos olhos = (fração de cima da altura, fração da largura a partir da qual começa).
POSES = [
    ("stand", "parada.jpeg", 1, 0.0467, (0.45, 0.5), "Parada, olhando pra gente"),
    ("sit", "sentada.jpeg", 1, 0.044, (0.35, 0.0), "Sentada"),
    ("purr", "sentada_olhos_fechados.jpeg", 1, 0.044, None, "Sentada de olhos fechados (ronronando)"),
    ("walk", "andando_passada_longa.jpeg", 8, 0.265, None, "Andando (8 quadros, passada longa)"),
    ("run", "correndo.jpeg", 4, 0.21, None, "Correndo"),
    ("jump", "pulando.jpeg", 4, 0.178, None, "Pulando (impulso, no ar, descendo, aterrissando)"),
    ("sleep", "dormindo_lado.jpeg", 3, 0.10, None, "Dormindo de lado (respirando: solta, meio, puxa o ar)"),
    ("lick", "lambendo.jpeg", 2, 0.062, None, "Se lambendo (língua pra fora / pra dentro)"),
    ("crouch", "cacando.jpeg", 2, 0.071, None, "Agachada, caçando"),
    ("stretch", "espreguicando.jpeg", 1, 0.075, None, "Espreguiçando"),
    ("hang", "pendurada.jpeg", 4, 0.068, None, "Pendurada pelo cangote"),
    ("reach", "alcancando.jpeg", 3, 0.12, None, "Pulando no cursor: decolando, esticada com as patas abertas, dando o tapa"),
    ("mug", "caneca.jpeg", 4, 0.065, None, "Caneca: em pé, tombando, caindo, quebrada no chão"),
    ("bowl", ("petisco.jpeg", 6, 0, 3), None, 0.23, None, "Pote de petisco: cheio, pela metade, vazio"),
    ("eat", "comendo_8.jpeg", 8, 0.21, None, "Comendo petisco (pote incluso, à direita; só a cabeça muda): "
     "no pote, no pote mordendo, subindo, mastigando, mastigando, lambendo os beiços, olhando, descendo"),
    ("waterBowl", "potes_agua.jpeg", 3, 0.055, None, "Pote de água: cheio, pela metade, vazio"),
    ("drink", "bebendo_8.jpeg", 8, 0.21, None, "Bebendo água (pote incluso, à direita; cabeça sempre baixa): "
     "língua na água, puxando, fechando, língua na água, puxando alto, engolindo, orelha mexendo, piscando"),
    ("lie", "deitando.jpeg", 4, 0.125, None, "Deitando: sentada, abaixando, deitada de bruços, se ajeitando para dormir"),
    ("roll", "rolando.jpeg", 4, 0.125, None, "Rolando: de bruços, tombando de lado, de lado, barriga pra cima"),
    ("wall", "parede.jpeg", 2, 0.097, None, "Agarrada na parede (à direita): agarrando, tomando impulso"),
]

# Poses em que a gata fica no lugar, mas o Gemini não a desenhou na mesma posição em cada quadro:
# os quadros são alinhados pelo centro da própria gata (e pela base), não pela faixa da imagem.
# (Caminhada e corrida ficam alinhadas pela faixa, porque foram desenhadas no lugar.)
ALIGN_BY_CAT = {"lick", "sleep", "hang", "wall", "reach"}
# Poses paradas (só um detalhe muda entre os quadros): alinhadas pelo encaixe de pixels com o quadro 1,
# para o corpo não "andar" de um quadro para o outro.
STATIC = {"lick", "sleep"}

# Poses que o Gemini desenhou viradas para a esquerda: espelhadas, para todas olharem para a direita
# (o app espelha de novo quando ela está virada para a esquerda).
MIRROR = {"sit", "purr"}

# Objetos (não a gata): cada quadro recortado no próprio tamanho, para ficar apoiado no chão.
TRIM_EACH = {"mug", "bowl", "waterBowl"}
# Quadros cuja base muda (ex.: o rabo desce abaixo das patas só num deles): cada um apoiado no chão pela
# própria base, sem perder o alinhamento horizontal.
BOTTOM_EACH = {"lie", "roll"}

OUTLINE = (58, 44, 41)
EYELID = (236, 226, 214)
MAX_COLORS = 64
# caracteres para a paleta ("." = transparente; aspas e barra invertida ficam de fora)
CHARS = list(string.ascii_letters + string.digits + "!#$%&()*+-/:;<=>?@[]^_{|}~")


def background(rgb):
    """Fundo = preto ligado à borda (o JPEG deixa ruído perto do preto, daí o limite 45)."""
    lum = rgb.mean(axis=2)
    h, w = lum.shape
    bg = np.zeros((h, w), bool)
    q = deque([(y, x) for y in range(h) for x in (0, w - 1)] + [(y, x) for x in range(w) for y in (0, h - 1)])
    while q:
        y, x = q.popleft()
        if 0 <= y < h and 0 <= x < w and not bg[y, x] and lum[y, x] < 45:
            bg[y, x] = True
            q.extend([(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)])
    return bg


def shrink(rgb, mask, scale):
    """Reduz com alfa pré-multiplicado (a borda não puxa a cor do fundo)."""
    h, w = mask.shape
    size = (max(1, round(w * scale)), max(1, round(h * scale)))
    a = mask[..., None].astype(float)
    pre = np.asarray(Image.fromarray(np.uint8(rgb * a)).resize(size, Image.BOX)).astype(float)
    al = np.asarray(Image.fromarray(np.uint8(mask * 255)).resize(size, Image.BOX)).astype(float)
    small = np.clip(pre / np.maximum(al[..., None] / 255, 1e-3), 0, 255).astype(int)
    return small, al >= 110


def drop_specks(mask):
    """Remove pedaços soltos pequenos (ex.: um pedaço do quadro vizinho que caiu na faixa)."""
    h, w = mask.shape
    seen = np.zeros_like(mask)
    parts = []
    for sy, sx in zip(*np.where(mask)):
        if seen[sy, sx]:
            continue
        comp, q = [], deque([(sy, sx)])
        seen[sy, sx] = True
        while q:
            y, x = q.popleft()
            comp.append((y, x))
            for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    q.append((ny, nx))
        parts.append(comp)
    biggest = max(len(c) for c in parts)
    out = np.zeros_like(mask)
    for comp in parts:
        if len(comp) >= 0.1 * biggest:
            ys, xs = zip(*comp)
            out[list(ys), list(xs)] = True
    return out


def with_outline(rgb, mask):
    """RGBA com contorno de 1 pixel em volta da máscara (com margem de 1 pixel)."""
    mask = np.pad(mask, 1)
    rgb = np.pad(rgb, ((1, 1), (1, 1), (0, 0)))
    p = np.pad(mask, 1)
    ring = (p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]) & ~mask
    rgba = np.zeros((*mask.shape, 4), np.uint8)
    rgba[mask, :3] = rgb[mask]
    rgba[mask, 3] = 255
    rgba[ring] = (*OUTLINE, 255)
    return rgba


def best_shift(ref, mov, reach=6):
    """Deslocamento (dy, dx) de `mov` que mais sobrepõe seus pixels aos de `ref` (mesmo tamanho)."""
    best, best_score = (0, 0), -1
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            score = (ref & np.roll(mov, (dy, dx), axis=(0, 1))).sum()
            if score > best_score:
                best, best_score = (dy, dx), score
    return best


def frames_of(path, n, scale, align_by_cat=False, static=False, holes=False):
    """Quadros de uma imagem: N faixas iguais, mesmo recorte vertical, colunas vazias comuns cortadas.

    Com align_by_cat, cada quadro é recortado justo na gata e centralizado horizontalmente.
    """
    rgb = np.asarray(Image.open(path).convert("RGB")).astype(float)
    cat = ~background(rgb)
    if holes:  # buracos fechados (ex.: dentro da alça da caneca) também são fundo
        cat &= rgb.mean(axis=2) >= 40
    h, w = cat.shape
    ys = np.where(cat.any(axis=1))[0]
    y0, y1 = ys.min(), ys.max() + 1
    cell = w // n
    frames = []
    for i in range(n):
        x0, x1 = i * cell, (i + 1) * cell
        small, mask = shrink(rgb[y0:y1, x0:x1], cat[y0:y1, x0:x1], scale)
        frames.append(with_outline(small, drop_specks(mask)))

    if align_by_cat:
        crops = []
        for f in frames:
            xs = np.where((f[..., 3] > 0).any(axis=0))[0]
            crops.append(f[:, xs.min():xs.max() + 1])
        width = max(c.shape[1] for c in crops)
        frames = []
        for c in crops:
            pad = width - c.shape[1]
            frames.append(np.pad(c, ((0, 0), (pad // 2, pad - pad // 2), (0, 0))))
        if static:
            m = 8
            frames = [np.pad(f, ((m, m), (m, m), (0, 0))) for f in frames]
            ref = frames[0][..., 3] > 0
            frames = [frames[0]] + [np.roll(f, best_shift(ref, f[..., 3] > 0), axis=(0, 1)) for f in frames[1:]]

    # corta colunas e linhas vazias em todos os quadros (mantém o alinhamento entre eles)
    used = np.any([f[..., 3] > 0 for f in frames], axis=0)
    ys, xs = np.where(used)
    return [f[ys.min():ys.max() + 1, xs.min():xs.max() + 1] for f in frames]


def blink_of(rgba, region):
    """Olhos fechados: na região dos olhos, pixel frio (o pelo é todo quente) vira pálpebra."""
    top, left = region
    out = rgba.copy()
    rgb = rgba[..., :3].astype(int)
    h, w = rgba.shape[:2]
    area = np.zeros((h, w), bool)
    area[: int(h * top), int(w * left):] = True
    lid = area & (rgba[..., 3] > 0) & (rgb[..., 2] - rgb[..., 0] >= 6)
    out[lid, :3] = EYELID
    for x in set(np.where(lid)[1]):
        col = np.where(lid[:, x])[0]
        out[int(round(col.mean())), x, :3] = OUTLINE
    return out


def main():
    images = []
    for name, f, n, scale, eyes, doc in POSES:
        if isinstance(f, tuple):  # só algumas faixas da imagem
            f, cells, first, n = f
            frames = frames_of(os.path.join(ASSETS, f), cells, scale, holes=name in TRIM_EACH)[first:first + n]
            used = np.any([im[..., 3] > 0 for im in frames], axis=0)
            ys, xs = np.where(used)
            frames = [im[ys.min():ys.max() + 1, xs.min():xs.max() + 1] for im in frames]
        else:
            frames = frames_of(os.path.join(ASSETS, f), n, scale, align_by_cat=name in ALIGN_BY_CAT,
                               static=name in STATIC, holes=name in TRIM_EACH)
        if name in TRIM_EACH:
            trimmed = []
            for im in frames:
                ys, xs = np.where(im[..., 3] > 0)
                trimmed.append(im[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
            frames = trimmed
        if name in BOTTOM_EACH:
            frames = [im[: np.where((im[..., 3] > 0).any(axis=1))[0].max() + 1] for im in frames]
        if name in MIRROR:
            frames = [np.ascontiguousarray(im[:, ::-1]) for im in frames]
        for i, im in enumerate(frames):
            nm = name if n == 1 else f"{name}{i}"
            images.append((nm, im, doc if n == 1 else f"{doc}, quadro {i + 1} de {n}"))
            if eyes:
                images.append((nm + "Blink", blink_of(im, eyes), doc + ", olhos fechados"))

    # paleta única para todas as artes
    opaque = np.concatenate([im[im[..., 3] > 0][:, :3] for _, im, _ in images])
    strip = Image.fromarray(opaque.reshape(1, -1, 3).astype(np.uint8))
    pal_img = strip.quantize(colors=MAX_COLORS, method=Image.Quantize.FASTOCTREE)
    pal = np.array(pal_img.getpalette()[: 3 * MAX_COLORS]).reshape(-1, 3)

    sprites, used = [], set()
    for name, im, doc in images:
        h, w = im.shape[:2]
        idx = np.asarray(Image.fromarray(im[..., :3]).quantize(palette=pal_img, dither=Image.Dither.NONE))
        rows = ["".join(CHARS[int(idx[y, x])] if im[y, x, 3] else "." for x in range(w)) for y in range(h)]
        used |= {int(idx[y, x]) for y in range(h) for x in range(w) if im[y, x, 3]}
        sprites.append((name, doc, w, h, rows))

    lines = [
        "import AppKit",
        "",
        "// ARQUIVO GERADO por tools/import_art.py a partir de assets/gemini/: edite o script, não este arquivo.",
        "",
        "/// Sprites da Clarinha (pixel arts do Gemini), com paleta própria (`.` = transparente).",
        "/// Todos olham para a direita; o app espelha quando ela anda para a esquerda.",
        "enum Art {",
        "    static let colors: [Character: NSColor] = [",
    ]
    for i in sorted(used):
        r, g, b = (pal[i] / 255).round(3)
        lines.append(f'        "{CHARS[i]}": NSColor(red: {r}, green: {g}, blue: {b}, alpha: 1),')
    lines += ["    ]", ""]
    for name, doc, w, h, rows in sprites:
        lines.append(f"    /// {doc} ({w}x{h})")
        lines.append(f"    static let {name}: [String] = [")
        lines += [f'        "{r}",' for r in rows]
        lines += ["    ]", ""]
    # centro do pote dentro dos desenhos dela comendo/bebendo, para o pote de verdade coincidir com ele:
    # pote azul (petisco) ou água azul-clara (água), só na parte de baixo (os olhos também são azuis)
    for sprite, const, doc in (("eat0", "eatBowlCenterX", "comendo"), ("drink3", "drinkBowlCenterX", "bebendo")):
        im = next(im for n, im, _ in images if n == sprite)
        rgb = im[..., :3].astype(int)
        blue = (im[..., 3] > 0) & (rgb[..., 2] - rgb[..., 0] > 30) & (rgb[..., 2] > 120)
        blue[: im.shape[0] * 3 // 4] = False
        bx = np.where(blue.any(axis=0))[0]
        lines += [
            f"    /// Centro do pote no desenho dela {doc}, em pixels a partir da esquerda (medido por tools/import_art.py).",
            f"    static let {const}: Double = {(bx.min() + bx.max() + 1) / 2}",
            "",
        ]
    names = ", ".join(f'("{n}", {n})' for n, *_ in sprites)
    lines += [
        "    /// Todos os sprites com nome (pré-visualização).",
        f"    static let all: [(String, [String])] = [{names}]",
        "}",
        "",
    ]
    with open(OUT, "w") as f:
        f.write("\n".join(lines))
    for name, _, w, h, _ in sprites:
        print(f"{name}: {w}x{h}")
    print(f"{len(used)} cores; escrito em {os.path.normpath(OUT)}")


if __name__ == "__main__":
    main()
