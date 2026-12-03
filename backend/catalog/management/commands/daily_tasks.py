from django.core.management import call_command
from django.core.management.base import BaseCommand, CommandError

from catalog.igdb import IgdbError
from catalog.services import sync_references
from catalog.upcoming import refresh_followed


class Command(BaseCommand):
    help = "À lancer une fois par jour : références, sorties à venir des suivis, ménage des jetons."

    def handle(self, *args, **options):
        call_command("flushexpiredtokens")
        try:
            missing = sync_references()
            result = refresh_followed()
        except IgdbError as error:
            raise CommandError(str(error)) from error
        for line in missing:
            self.stderr.write(f"Traduction manquante — {line}")
        self.stdout.write(
            "Studios : {companies}, consoles : {platforms}, jeux à venir : {games}, jeux revérifiés : {stale}".format(
                **result
            )
        )
