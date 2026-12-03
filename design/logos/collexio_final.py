"""Version affinée du logo 1 de Collexio. Écrit dans collexio/final/."""
import math

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

from dessiner import FONT, HERE, svg

OUT = HERE / "collexio" / "final"
INK, BLUE, CORAL, WHITE = "#10131A", "#8CB4FF", "#FF6B6B", "#FFFFFF"


def rounded(points, radius):
    """Polygone à angles droits, coins adoucis."""
    path = []
    for i, (x, y) in enumerate(points):
        (px, py), (nx, ny) = points[i - 1], points[(i + 1) % len(points)]
        a, b = math.dist((x, y), (px, py)), math.dist((x, y), (nx, ny))
        start = x + (px - x) / a * radius, y + (py - y) / a * radius
        end = x + (nx - x) / b * radius, y + (ny - y) / b * radius
        turn = (x - px) * (ny - y) - (y - py) * (nx - x) > 0
        path.append(f"{'L' if i else 'M'}{start[0]:g} {start[1]:g}A{radius} {radius} 0 0 {int(turn)} {end[0]:g} {end[1]:g}")
    return "".join(path) + "z"


# Montant 26, bras 24 : à épaisseur égale, les horizontales paraissent plus lourdes.
# La pièce est engagée d'un tiers, avec 6 de jeu : elle entre sans que le C devienne un G.
C = rounded([(8, 8), (70, 8), (70, 32), (34, 32), (34, 68), (70, 68), (70, 92), (8, 92)], 2.5)
PIECE = rounded([(62, 38), (86, 38), (86, 62), (62, 62)], 2.5)
LEFT, RIGHT = 8, 86


def mark(c, piece):
    return f'<path fill="{c}" d="{C}"/><path fill="{piece}" d="{PIECE}"/>'


def icon(ground, c, piece):
    dx, dy = 512 - 3.4 * (LEFT + RIGHT), 512 - 3.4 * 100
    return svg(1024, 1024, f'<rect width="1024" height="1024" fill="{ground}"/><g transform="translate({dx:g} {dy:g}) scale(6.8)">{mark(c, piece)}</g>')


def logo(text, c, piece, word="collexio"):
    """Manrope ExtraBold resserrée paire par paire. Le point du i est la pièce."""
    font = instantiateVariableFont(TTFont(FONT), {"wght": 800})
    glyphs, names = font.getGlyphSet(), font.getBestCmap()
    stem = BoundsPen(glyphs)
    glyphs[names[ord("l")]].draw(stem)
    k = 84 / stem.bounds[3]  # les « l » ont la hauteur du symbole
    space = {"co": -3.5, "ol": -2.5, "ll": -1.5, "le": -2.5, "ex": -4, "xi": -3, "io": -2.5, "es": -2.5, "ss": -2, "si": -2}
    x, dot = 116, ""
    pen = SVGPathPen(glyphs, ntos=lambda v: f"{v:.2f}".rstrip("0").rstrip("."))
    for i, char in enumerate(word):
        glyph = glyphs[names[ord("ı" if char == "i" else char)]]
        box = BoundsPen(glyphs)
        glyph.draw(box)
        if i == 0:
            x -= box.bounds[0] * k
        glyph.draw(TransformPen(pen, (k, 0, 0, -k, x, 92)))
        if char == "i":
            middle, top = x + (box.bounds[0] + box.bounds[2]) / 2 * k, 8
            size = 84 - box.bounds[3] * k - 6  # même jeu de 6 que la pièce
            a, b = middle - size / 2, middle + size / 2
            dot = rounded([(a, top), (b, top), (b, top + size), (a, top + size)], 1.8)
        end = x + box.bounds[2] * k
        x += glyph.width * k + space.get(word[i:i + 2], 0)
    body = f'{mark(c, piece)}<path fill="{text}" d="{pen.getCommands()}"/><path fill="{piece}" d="{dot}"/>'
    return svg(round(end - LEFT, 2), 88, f'<g transform="translate({-LEFT} -6)">{body}</g>')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    files = {
        "icone-a-nuit": icon(INK, BLUE, CORAL),
        "icone-b-ciel": icon(BLUE, INK, INK),
        "icone-c-bleu": icon("#3F6FD8", WHITE, "#FFD0CC"),
        "icone-teintee": icon("#000000", "#FFFFFF", "#A8A8A8"),
        "logo-fond-sombre": logo(WHITE, BLUE, CORAL),
        "logo-noir": logo("#000", "#000", "#000"),
        "logo-blanc": logo("#fff", "#fff", "#fff"),
        "symbole-noir": svg(100, 100, mark("#000", "#000")),
        "symbole-blanc": svg(100, 100, mark("#fff", "#fff")),
    }
    for name, content in files.items():
        (OUT / f"{name}.svg").write_text(content)


if __name__ == "__main__":
    main()
