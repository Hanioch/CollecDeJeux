from rest_framework import serializers

from catalog.serializers import GameSerializer, PlatformSerializer

from .models import CollectionItem, WishlistItem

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
