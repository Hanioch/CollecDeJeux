import os
import subprocess
from datetime import date, timedelta

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.utils import timezone

PREFIX = "collessio-"
SUFFIX = ".dump"


class Command(BaseCommand):
    help = "Copie la base dans BACKUP_DIR et efface les copies de plus de 30 jours. À lancer chaque nuit."

    def handle(self, *args, **options):
        folder = settings.BACKUP_DIR
        folder.mkdir(parents=True, exist_ok=True)
        folder.chmod(0o700)
        today = timezone.localdate()
        target = folder / f"{PREFIX}{today:%Y-%m-%d}{SUFFIX}"
        partial = target.with_suffix(".partiel")
        db = settings.DATABASES["default"]
        env = {
            **os.environ,
            "PGHOST": db["HOST"],
            "PGPORT": str(db["PORT"]),
            "PGUSER": db["USER"],
            "PGPASSWORD": db["PASSWORD"],
        }
        command = ["pg_dump", "--format=custom", "--no-owner", "--file", str(partial), db["NAME"]]
        try:
            result = subprocess.run(command, env=env, capture_output=True, text=True, timeout=1800)
        except (OSError, subprocess.TimeoutExpired) as error:
            partial.unlink(missing_ok=True)
            raise CommandError(f"pg_dump impossible : {error}") from error
        if result.returncode != 0:
            partial.unlink(missing_ok=True)
            raise CommandError(f"pg_dump a échoué : {result.stderr.strip()}")
        partial.chmod(0o600)
        partial.replace(target)

        # La politique de confidentialité promet : rien de plus de 30 jours.
        limit = today - timedelta(days=settings.BACKUP_KEEP_DAYS)
        kept = 0
        for path in folder.glob(f"{PREFIX}*{SUFFIX}"):
            try:
                day = date.fromisoformat(path.name.removeprefix(PREFIX).removesuffix(SUFFIX))
            except ValueError:
                continue
            if day <= limit:
                path.unlink()
            else:
                kept += 1
        self.stdout.write(f"Sauvegarde : {target.name}, {kept} copies gardées.")
