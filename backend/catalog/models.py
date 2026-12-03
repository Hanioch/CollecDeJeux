"""Cache local des données IGDB. Les clés primaires sont les identifiants IGDB."""

from django.db import models

from .translations import GENRES_FR, THEMES_FR


class IgdbModel(models.Model):
    id = models.PositiveBigIntegerField(primary_key=True)
    name = models.CharField(max_length=255)
    synced_at = models.DateTimeField(auto_now=True)

    class Meta:
        abstract = True
        ordering = ["name"]

    def __str__(self):
        return self.name


class Genre(IgdbModel):
    @property
    def name_fr(self):
        return GENRES_FR.get(self.pk)


class Theme(IgdbModel):
    @property
    def name_fr(self):
        return THEMES_FR.get(self.pk)


class Platform(IgdbModel):
    abbreviation = models.CharField(max_length=64, blank=True)
    logo_image_id = models.CharField(max_length=64, blank=True)
    upcoming_synced_at = models.DateTimeField(null=True, blank=True)


class Company(IgdbModel):
    logo_image_id = models.CharField(max_length=64, blank=True)
    upcoming_synced_at = models.DateTimeField(null=True, blank=True)


class Franchise(models.Model):
    """Licence. IGDB a deux listes (franchises, collections) dont les identifiants se recoupent."""

    class Kind(models.TextChoices):
        FRANCHISE = "franchise"
        COLLECTION = "collection"

    kind = models.CharField(max_length=10, choices=Kind.choices)
    igdb_id = models.PositiveBigIntegerField()
    name = models.CharField(max_length=255)
    synced_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        constraints = [models.UniqueConstraint(fields=["kind", "igdb_id"], name="unique_franchise")]

    def __str__(self):
        return self.name


class Game(models.Model):
    id = models.PositiveBigIntegerField(primary_key=True)
    name = models.CharField(max_length=255)
    summary = models.TextField(blank=True)
    storyline = models.TextField(blank=True)
    cover_image_id = models.CharField(max_length=64, blank=True)
    igdb_url = models.URLField(max_length=500, blank=True)
    first_release_date = models.DateField(null=True, blank=True, db_index=True)
    # Référence IGDB game_types (0 : jeu principal, 8 : remake, 9 : remaster…).
    game_type = models.PositiveSmallIntegerField(null=True, blank=True)
    # Référence IGDB game_statuses (6 : annulé, 7 : rumeur…). Souvent absent.
    game_status = models.PositiveSmallIntegerField(null=True, blank=True)
    # Nombre de joueurs IGDB qui attendent le jeu.
    hypes = models.PositiveIntegerField(default=0)

    # Édition (Gold, GOTY…) : simple identifiant, le jeu parent n'est pas toujours en cache.
    version_parent_igdb_id = models.PositiveBigIntegerField(null=True, blank=True, db_index=True)
    version_title = models.CharField(max_length=255, blank=True)

    # Durée de vie, en secondes.
    time_hastily = models.PositiveIntegerField(null=True, blank=True)
    time_normally = models.PositiveIntegerField(null=True, blank=True)
    time_completely = models.PositiveIntegerField(null=True, blank=True)
    time_count = models.PositiveIntegerField(null=True, blank=True)

    genres = models.ManyToManyField(Genre, blank=True, related_name="games")
    themes = models.ManyToManyField(Theme, blank=True, related_name="games")
    platforms = models.ManyToManyField(Platform, blank=True, related_name="games")
    franchises = models.ManyToManyField(Franchise, blank=True, related_name="games")
    # La licence affichée sur la fiche, choisie parmi `franchises`.
    main_franchise = models.ForeignKey(
        Franchise, null=True, blank=True, on_delete=models.SET_NULL, related_name="+"
    )
    companies = models.ManyToManyField(Company, through="GameCompany", related_name="games")

    # Dernière récupération de la fiche complète. Nul : jeu connu seulement par une liste.
    details_synced_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["name"]

    def __str__(self):
        return self.name

    def display_release(self):
        """Sortie européenne, sinon mondiale, sinon la plus ancienne. None si inconnue."""
        return ReleaseDate.preferred(self.release_dates.all())


class GameCompany(models.Model):
    game = models.ForeignKey(Game, on_delete=models.CASCADE, related_name="game_companies")
    company = models.ForeignKey(Company, on_delete=models.CASCADE, related_name="game_companies")
    developer = models.BooleanField(default=False)
    publisher = models.BooleanField(default=False)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["game", "company"], name="unique_game_company")]


class ReleaseDate(models.Model):
    EUROPE = 1
    WORLDWIDE = 8
    # Référence IGDB release_date_statuses : alpha, bêta, hors ligne, annulé,
    # accès en avance, compatibilité numérique, patch « next-gen ».
    NOT_A_RELEASE = (1, 2, 4, 5, 34, 35, 36)

    class Precision(models.IntegerChoices):
        """Référence IGDB date_formats."""

        DAY = 0
        MONTH = 1
        YEAR = 2
        Q1 = 3
        Q2 = 4
        Q3 = 5
        Q4 = 6
        TBD = 7

    id = models.PositiveBigIntegerField(primary_key=True)
    game = models.ForeignKey(Game, on_delete=models.CASCADE, related_name="release_dates")
    platform = models.ForeignKey(Platform, on_delete=models.CASCADE, related_name="release_dates")
    date = models.DateField(null=True, blank=True, db_index=True)
    precision = models.PositiveSmallIntegerField(choices=Precision.choices, default=Precision.TBD)
    # Références IGDB release_date_regions et release_date_statuses.
    region = models.PositiveSmallIntegerField(null=True, blank=True)
    status = models.PositiveSmallIntegerField(null=True, blank=True)

    class Meta:
        ordering = ["date"]

    @classmethod
    def preferred(cls, releases):
        rank = {cls.EUROPE: 0, cls.WORLDWIDE: 1}
        dated = [r for r in releases if r.date and r.status not in cls.NOT_A_RELEASE]
        return min(dated, key=lambda r: (rank.get(r.region, 2), r.date), default=None)


class IgdbState(models.Model):
    """Ligne unique : jeton Twitch et cadence, partagés entre tous les processus."""

    access_token = models.CharField(max_length=255, blank=True)
    token_expires_at = models.DateTimeField(null=True, blank=True)
    next_request_ms = models.BigIntegerField(default=0)


class IgdbSlot(models.Model):
    """Une ligne par requête simultanée autorisée. Le bail expire si un processus meurt."""

    leased_until_ms = models.BigIntegerField(default=0)
