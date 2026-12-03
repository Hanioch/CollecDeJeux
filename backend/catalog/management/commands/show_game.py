from django.core.management.base import BaseCommand, CommandError

from catalog.igdb import IgdbError
from catalog.services import GameNotFound, get_game


class Command(BaseCommand):
    help = "Affiche la fiche d'un jeu à partir de son identifiant IGDB."

    def add_arguments(self, parser):
        parser.add_argument("igdb_id", type=int)

    def handle(self, igdb_id, **options):
        try:
            game = get_game(igdb_id)
        except IgdbError as error:
            raise CommandError(str(error)) from error
        except GameNotFound as error:
            raise CommandError(f"Aucun jeu IGDB {igdb_id}.") from error
        companies = list(game.game_companies.select_related("company"))
        release = game.display_release()
        rows = {
            "Titre": game.name,
            "Développeur": ", ".join(c.company.name for c in companies if c.developer),
            "Éditeur": ", ".join(c.company.name for c in companies if c.publisher),
            "Genres": ", ".join(g.name_fr for g in game.genres.all() if g.name_fr),
            "Thèmes": ", ".join(t.name_fr for t in game.themes.all() if t.name_fr),
            "Licence": game.main_franchise,
            "Sortie": release and f"{release.date} ({release.get_precision_display()})",
            "Durée": game.time_hastily and f"{round(game.time_hastily / 3600)} h",
            "Plateformes": ", ".join(p.name for p in game.platforms.all()),
            "Synopsis (EN)": game.summary,
            "Récupérée le": game.details_synced_at,
        }
        for label, value in rows.items():
            if value:
                self.stdout.write(f"{label} : {value}")
