import subprocess
from datetime import date, timedelta

import pytest
from django.core.management import CommandError, call_command
from django.utils import timezone


@pytest.fixture
def folder(settings, tmp_path):
    settings.BACKUP_DIR = tmp_path / "sauvegardes"
    return settings.BACKUP_DIR


def fake_dump(monkeypatch, returncode=0):
    calls = []

    def run(command, env, **kwargs):
        calls.append((command, env))
        path = command[command.index("--file") + 1]
        open(path, "w").write("dump")
        return subprocess.CompletedProcess(command, returncode, "", "erreur")

    monkeypatch.setattr(subprocess, "run", run)
    return calls


def test_backup_keeps_thirty_days(folder, monkeypatch, settings):
    folder.mkdir()
    today = timezone.localdate()
    for days in (1, 29, 30, 45):
        (folder / f"collessio-{today - timedelta(days=days):%Y-%m-%d}.dump").write_text("ancien")
    (folder / "autre-fichier.txt").write_text("garde")
    calls = fake_dump(monkeypatch)
    call_command("backup_database")
    names = sorted(p.name for p in folder.iterdir())
    expected = sorted(
        [f"collessio-{today - timedelta(days=d):%Y-%m-%d}.dump" for d in (0, 1, 29)] + ["autre-fichier.txt"]
    )
    assert names == expected
    command, env = calls[0]
    assert command[0] == "pg_dump" and command[-1] == settings.DATABASES["default"]["NAME"]
    assert env["PGPASSWORD"] == settings.DATABASES["default"]["PASSWORD"]
    assert oct(folder.stat().st_mode)[-3:] == "700"
    assert oct((folder / f"collessio-{today:%Y-%m-%d}.dump").stat().st_mode)[-3:] == "600"


def test_failed_backup_leaves_nothing(folder, monkeypatch):
    fake_dump(monkeypatch, returncode=1)
    with pytest.raises(CommandError, match="pg_dump a échoué"):
        call_command("backup_database")
    assert list(folder.iterdir()) == []


def test_real_dump_when_pg_dump_is_installed(folder, db):
    """Vraie copie de la base de test, si pg_dump est là (comme chez l'hébergeur)."""
    from shutil import which

    if not which("pg_dump"):
        pytest.skip("pg_dump absent")
    call_command("backup_database")
    dump = folder / f"collessio-{date.today():%Y-%m-%d}.dump"
    assert dump.read_bytes().startswith(b"PGDMP")
