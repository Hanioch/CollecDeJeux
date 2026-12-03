from rest_framework import serializers

from .models import Company, Game, Platform, ReleaseDate


class PlatformSerializer(serializers.ModelSerializer):
    class Meta:
        model = Platform
        fields = ["id", "name", "abbreviation", "logo_image_id"]


class CompanySerializer(serializers.ModelSerializer):
    class Meta:
        model = Company
        fields = ["id", "name", "logo_image_id"]


class GameSerializer(serializers.ModelSerializer):
    """Jeu dans une liste."""

    platforms = PlatformSerializer(many=True)

    class Meta:
        model = Game
        fields = ["id", "name", "cover_image_id", "first_release_date", "platforms"]


class NewsGameSerializer(GameSerializer):
    release_precision = serializers.SerializerMethodField()

    class Meta(GameSerializer.Meta):
        fields = GameSerializer.Meta.fields + ["release_precision"]

    def get_release_precision(self, game):
        return precision_name(game.release_precision)


def translated(items):
    return [{"id": item.pk, "name": item.name_fr} for item in items if item.name_fr]


def precision_name(value):
    return ReleaseDate.Precision(value).name.lower()


class GameDetailSerializer(GameSerializer):
    developers = serializers.SerializerMethodField()
    publishers = serializers.SerializerMethodField()
    genres = serializers.SerializerMethodField()
    themes = serializers.SerializerMethodField()
    franchise = serializers.SerializerMethodField()
    release = serializers.SerializerMethodField()
    hours = serializers.SerializerMethodField()
    editions = serializers.SerializerMethodField()
    # En anglais : l'iPhone le traduit, ou ne l'affiche pas.
    summary_en = serializers.CharField(source="summary")

    class Meta(GameSerializer.Meta):
        fields = GameSerializer.Meta.fields + [
            "developers",
            "publishers",
            "genres",
            "themes",
            "franchise",
            "release",
            "hours",
            "editions",
            "summary_en",
        ]

    def _companies(self, game, role):
        links = game.game_companies.filter(**{role: True}).select_related("company").order_by("company__name")
        return CompanySerializer([link.company for link in links], many=True).data

    def get_developers(self, game):
        return self._companies(game, "developer")

    def get_publishers(self, game):
        return self._companies(game, "publisher")

    def get_genres(self, game):
        return translated(game.genres.all())

    def get_themes(self, game):
        return translated(game.themes.all())

    def get_franchise(self, game):
        franchise = game.main_franchise
        return franchise and {"id": franchise.pk, "name": franchise.name}

    def get_release(self, game):
        release = game.display_release()
        return release and {"date": release.date, "precision": precision_name(release.precision)}

    def get_hours(self, game):
        values = {"main": game.time_hastily, "normal": game.time_normally, "complete": game.time_completely}
        hours = {name: max(1, round(seconds / 3600)) for name, seconds in values.items() if seconds}
        return hours or None

    def get_editions(self, game):
        titles = Game.objects.filter(version_parent_igdb_id=game.pk).exclude(version_title="")
        return list(titles.order_by("version_title").values_list("version_title", flat=True).distinct())
