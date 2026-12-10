from rest_framework import serializers

from catalog.serializers import GameSerializer, PlatformSerializer

from catalog.models import Game

from .models import CollectionItem, Review, TierList, WishlistItem

MAX_ID = 2**31 - 1


class WishInput(serializers.Serializer):
    id = serializers.UUIDField()
    game_id = serializers.IntegerField(min_value=1, max_value=MAX_ID)
    platform_id = serializers.IntegerField(min_value=1, max_value=MAX_ID)
    added_at = serializers.DateTimeField()
    modified_at = serializers.DateTimeField()


class CollectionInput(WishInput):
    format = serializers.ChoiceField(CollectionItem.Format.choices)
    edition = serializers.CharField(max_length=255, default="Standard")
    status = serializers.ChoiceField(CollectionItem.Status.choices)


class WishlistItemSerializer(serializers.ModelSerializer):
    game = GameSerializer()
    platform = PlatformSerializer()

    class Meta:
        model = WishlistItem
        fields = ["id", "game", "platform", "added_at", "modified_at"]


class CollectionItemSerializer(WishlistItemSerializer):
    class Meta:
        model = CollectionItem
        fields = WishlistItemSerializer.Meta.fields + ["format", "edition", "status"]


class ReviewInput(serializers.Serializer):
    id = serializers.UUIDField()
    game_id = serializers.IntegerField(min_value=1, max_value=MAX_ID)
    score = serializers.IntegerField(min_value=0, max_value=Review.MAX_SCORE)
    text = serializers.CharField(max_length=5000, allow_blank=True, default="")
    top_rank = serializers.IntegerField(min_value=1, max_value=Review.TOP_SIZE, allow_null=True, default=None)
    added_at = serializers.DateTimeField()
    modified_at = serializers.DateTimeField()


class ReviewSerializer(serializers.ModelSerializer):
    game = GameSerializer()

    class Meta:
        model = Review
        fields = ["id", "game", "score", "text", "top_rank", "added_at", "modified_at"]


class TierInput(serializers.Serializer):
    name = serializers.CharField(max_length=30)
    game_ids = serializers.ListField(
        child=serializers.IntegerField(min_value=1, max_value=MAX_ID), max_length=1000, default=list
    )


class TierListInput(serializers.Serializer):
    id = serializers.UUIDField()
    title = serializers.CharField(max_length=100)
    tiers = serializers.ListField(child=TierInput(), min_length=TierList.TIER_COUNT, max_length=TierList.TIER_COUNT)
    unranked_ids = serializers.ListField(
        child=serializers.IntegerField(min_value=1, max_value=MAX_ID), max_length=1000, default=list
    )
    added_at = serializers.DateTimeField()
    modified_at = serializers.DateTimeField()

    def validate(self, data):
        ids = [pk for tier in data["tiers"] for pk in tier["game_ids"]] + data["unranked_ids"]
        if len(ids) != len(set(ids)):
            raise serializers.ValidationError({"tiers": ["Un jeu ne peut être qu'à une seule place."]})
        return data


class TierListSerializer(serializers.ModelSerializer):
    """Les jeux sont lus d'un coup pour toutes les listes : `games` dans le contexte, par identifiant."""

    tiers = serializers.SerializerMethodField()
    unranked = serializers.SerializerMethodField()

    class Meta:
        model = TierList
        fields = ["id", "title", "tiers", "unranked", "added_at", "modified_at"]

    def _games(self, ids):
        games = self.context["games"]
        return GameSerializer([games[pk] for pk in ids if pk in games], many=True).data

    def get_tiers(self, tier_list):
        return [{"name": tier["name"], "games": self._games(tier["game_ids"])} for tier in tier_list.tiers]

    def get_unranked(self, tier_list):
        return self._games(tier_list.unranked_ids)

    @staticmethod
    def context_for(tier_lists):
        ids = {pk for tier_list in tier_lists for tier in tier_list.tiers for pk in tier["game_ids"]}
        ids |= {pk for tier_list in tier_lists for pk in tier_list.unranked_ids}
        return {"games": Game.objects.prefetch_related("platforms").in_bulk(ids)}
