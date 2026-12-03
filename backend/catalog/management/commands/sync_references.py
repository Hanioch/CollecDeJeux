from django.core.management.base import BaseCommand, CommandError

from catalog.igdb import IgdbError
from catalog.services import sync_references


class Command(BaseCommand):
    help = "Charge les genres, thèmes et plateformes depuis IGDB."

    def handle(self, *args, **options):
        try:
            missing = sync_references()
        except IgdbError as error:
            raise CommandError(str(error)) from error
        for line in missing:
            self.stderr.write(f"Traduction manquante — {line}")
        self.stdout.write("Références à jour.")
