"""Genres et thèmes IGDB en français, par identifiant IGDB.

Un identifiant absent n'est pas affiché : jamais de texte anglais dans l'app.
`manage.py sync_references` signale les traductions manquantes.
"""

GENRES_FR = {
    2: "Point and click",
    4: "Combat",
    5: "Tir",
    7: "Musique",
    8: "Plateforme",
    9: "Réflexion",
    10: "Course",
    11: "Stratégie en temps réel",
    12: "Jeu de rôle",
    13: "Simulation",
    14: "Sport",
    15: "Stratégie",
    16: "Stratégie au tour par tour",
    24: "Tactique",
    25: "Beat them all",
    26: "Quiz",
    30: "Flipper",
    31: "Aventure",
    32: "Indépendant",
    33: "Arcade",
    34: "Visual novel",
    35: "Cartes et plateau",
    36: "MOBA",
}

THEMES_FR = {
    1: "Action",
    17: "Fantasy",
    18: "Science-fiction",
    19: "Horreur",
    20: "Thriller",
    21: "Survie",
    22: "Historique",
    23: "Infiltration",
    27: "Comédie",
    28: "Gestion",
    31: "Drame",
    32: "Documentaire",
    33: "Bac à sable",
    34: "Éducatif",
    35: "Enfants",
    38: "Monde ouvert",
    39: "Guerre",
    40: "Jeu festif",
    41: "4X",
    42: "Érotique",
    43: "Mystère",
    44: "Romance",
}
