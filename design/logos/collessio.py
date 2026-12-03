"""Logo et icônes retenus : Collessio, icône A. Écrit dans collessio/."""
from collexio_final import BLUE, CORAL, HERE, WHITE, INK, icon, logo, mark
from dessiner import svg

OUT = HERE / "collessio"


def main():
    OUT.mkdir(exist_ok=True)
    files = {
        "icone": icon(INK, BLUE, CORAL),
        "icone-teintee": icon("#000000", "#FFFFFF", "#A8A8A8"),
        "logo-fond-sombre": logo(WHITE, BLUE, CORAL, "collessio"),
        "logo-noir": logo("#000", "#000", "#000", "collessio"),
        "logo-blanc": logo("#fff", "#fff", "#fff", "collessio"),
        "symbole-noir": svg(100, 100, mark("#000", "#000")),
        "symbole-blanc": svg(100, 100, mark("#fff", "#fff")),
    }
    for name, content in files.items():
        (OUT / f"{name}.svg").write_text(content)


if __name__ == "__main__":
    main()
