"""Dessine les logos en SVG. Dépend de fonttools : les noms sont convertis en tracés (Manrope, OFL)."""
import math
from pathlib import Path

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.svgLib.path import parse_path
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

HERE = Path(__file__).parent
FONT = HERE.parent.parent / "ios/CollecDeJeux/Resources/Manrope.ttf"


def r(x, y, w, h, c="A"):
    return f"M{x} {y}h{w}v{h}h{-w}z", c


def arcs(cx, side, radius=33, width=19, angle=90):
    """Arc épais ouvert vers l'extérieur, extrémités coupées net."""
    a, out, inn = math.radians(angle), radius + width / 2, radius - width / 2
    p = lambda q, s: f"{cx + side * q * math.cos(a):.2f} {50 + s * q * math.sin(a):.2f}"
    f = 1 if side > 0 else 0
    return f"M{p(out, -1)}A{out} {out} 0 0 {f} {p(out, 1)}L{p(inn, 1)}A{inn} {inn} 0 0 {1 - f} {p(inn, -1)}z", "A"


# Symboles sur une grille de 100. A : couleur principale, B : accent.
LOGOS = {
    "Collexio": {
        "colors": ("#8CB4FF", "#10131A", "#FFFFFF"),
        "weight": 800,
        "marks": {
            "piece": ("La pièce rangée", [("M6 8H68V32H32V68H68V92H6z", "A"), r(68, 38, 24, 24, "B")]),
            "disque": ("Le disque dans la fente", [("M62 8A42 42 0 0 0 62 92V63A13 13 0 0 1 62 37z", "A"), r(69, 8, 15, 84, "B")]),
            "dos-a-dos": ("Deux C font un X", [arcs(13.5, 1), arcs(86.5, -1)]),
            "grille": ("Le C en jaquettes", [r(x, y, 22, 27, "B" if (x, y) == (66, 4) else "A")
                       for x, y in [(12, 4), (39, 4), (66, 4), (12, 36), (12, 68), (39, 68), (66, 68)]]),
        },
    },
    "Pixoteque": {
        "colors": ("#123D33", "#F2B7C4", "#FFFFFF"),
        "weight": 700,
        "marks": {
            "pixel-sorti": ("Le pixel sorti du P", [("M23 5H77V59H41V95H23zM41 23V41H59V23z", "A"), r(59, 77, 18, 18, "B")]),
            "q": ("Le Q rond et carré", [("M83.47 60A40 40 0 1 0 60 83.47V62.97A22 22 0 1 1 62.97 60z", "A"), r(67, 67, 23, 23, "B")]),
            "de": ("Le X est un cinq de dé", [r(x, y, 27, 27, "B" if x == y == 36.5 else "A")
                   for x, y in [(9.5, 9.5), (63.5, 9.5), (36.5, 36.5), (9.5, 63.5), (63.5, 63.5)]]),
            "maison": ("La maison des jeux", [("M40 6H60V18H76V30H92V42H8V30H24V18H40z", "A"),
                       r(16, 48, 17, 33, "B"), r(38, 57, 11, 24, "B"), r(54, 48, 11, 33, "B"), r(70, 53, 14, 28, "B"), r(8, 86, 84, 10)]),
        },
    },
    "Ludotech": {
        "colors": ("#2B2560", "#F4C430", "#FFFFFF"),
        "weight": 800,
        "marks": {
            "boitier": ("Le L est la tranche", [("M8 24L24 8V76H92L76 92H8z", "A"), r(31, 8, 61, 61, "B")]),
            "monogramme": ("L et T emboîtés", [("M34 6H94V28H75V66H53V28H34z", "B"), ("M6 6H28V72H94V94H6z", "A")]),
            "joystick": ("Le L joystick", [("M24 41H40V72H88V94H24z", "A"), ("M32 5A19 19 0 1 0 32 43A19 19 0 1 0 32 5z", "B")]),
            "bille": ("La bille dans le L", [("M8 8H26A66 66 0 0 0 92 74V92H8z", "A"), ("M63 18A19 19 0 1 0 63 56A19 19 0 1 0 63 18z", "B")]),
        },
    },
}


def wordmark(text, weight):
    """Renvoie (tracé, gauche, droite), ligne de base à 0, pour un corps de 100."""
    font = instantiateVariableFont(TTFont(FONT), {"wght": weight})
    glyphs, cmap, scale = font.getGlyphSet(), font.getBestCmap(), 100 / font["head"].unitsPerEm
    x, paths = 0, SVGPathPen(glyphs, ntos=lambda v: f"{v:.2f}".rstrip("0").rstrip("."))
    bounds = BoundsPen(glyphs)
    for char in text:
        glyph = glyphs[cmap[ord(char)]]
        for pen in (paths, bounds):
            glyph.draw(TransformPen(pen, (scale, 0, 0, -scale, x, 0)))
        x += glyph.width * scale - 2.5
    return paths.getCommands(), bounds.bounds[0], bounds.bounds[2]


def box(mark):
    pen = BoundsPen(None)
    for d, _ in mark:
        parse_path(d, pen)
    return pen.bounds


def shapes(mark, a, b):
    return "".join(f'<path fill="{a if c == "A" else b}" fill-rule="evenodd" d="{d}"/>' for d, c in mark)


def svg(w, h, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:g} {h:g}">{body}</svg>\n'


def main():
    for name, brand in LOGOS.items():
        folder = HERE / name.lower()
        folder.mkdir(exist_ok=True)
        ground, main_color, accent = brand["colors"]
        letters, left, right = wordmark(name.lower(), brand["weight"])
        for number, (slug, (_, mark)) in enumerate(brand["marks"].items(), 1):
            base = folder / f"{number}-{slug}"
            x0, y0, x1, y1 = box(mark)
            # Centré sur son encombrement réel, pas sur la grille.
            dx, dy = 512 - 3.05 * (x0 + x1), 512 - 3.05 * (y0 + y1)
            icon = f'<rect width="1024" height="1024" fill="{ground}"/><g transform="translate({dx:.1f} {dy:.1f}) scale(6.1)">{shapes(mark, main_color, accent)}</g>'
            Path(f"{base}-icone.svg").write_text(svg(1024, 1024, icon))
            Path(f"{base}-noir.svg").write_text(svg(100, 100, shapes(mark, "#000", "#000")))
            Path(f"{base}-blanc.svg").write_text(svg(100, 100, shapes(mark, "#fff", "#fff")))
            start = x1 + 32 - left
            width = start + right - x0
            for suffix, color in (("noir", "#000"), ("blanc", "#fff")):
                body = f'{shapes(mark, color, color)}<path fill="{color}" transform="translate({start:.2f} 80)" d="{letters}"/>'
                Path(f"{base}-logo-{suffix}.svg").write_text(svg(width, 104, f'<g transform="translate({-x0:.2f} 0)">{body}</g>'))


if __name__ == "__main__":
    main()
