from rest_framework import serializers

from catalog.serializers import GameSerializer, PlatformSerializer

from .models import CollectionItem, Review, WishlistItem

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
