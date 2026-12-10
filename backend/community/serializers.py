from rest_framework import serializers

from catalog.serializers import GameSerializer, PlatformSerializer

from .models import Report
from .services import clean_text


class PublicReviewSerializer(serializers.Serializer):
    id = serializers.UUIDField()
    game = GameSerializer()
    score = serializers.IntegerField()
    text = serializers.SerializerMethodField()
    top_rank = serializers.IntegerField(allow_null=True)

    def get_text(self, review):
        return clean_text(review.text)


class PublicTierSerializer(serializers.Serializer):
    name = serializers.CharField()
    games = GameSerializer(many=True)


class PublicTierListSerializer(serializers.Serializer):
    id = serializers.UUIDField()
    title = serializers.CharField()
    tiers = PublicTierSerializer(many=True)
    unranked = GameSerializer(many=True)


class PublicItemSerializer(serializers.Serializer):
    game = GameSerializer()
    platform = PlatformSerializer()


class PublicProfileSerializer(serializers.Serializer):
    handle = serializers.CharField()
    member_since = serializers.DateTimeField()
    # Absents quand leur propriétaire ne les montre pas.
    reviews = PublicReviewSerializer(many=True, required=False)
    top = PublicReviewSerializer(many=True, required=False)
    tier_lists = PublicTierListSerializer(many=True, required=False)
    collection = PublicItemSerializer(many=True, required=False)

    def to_representation(self, data):
        return {key: value for key, value in super().to_representation(data).items() if key in data}


class ReportInput(serializers.Serializer):
    handle = serializers.CharField(max_length=40)
    kind = serializers.ChoiceField(Report.Kind.choices)
    object_id = serializers.UUIDField(required=False, allow_null=True, default=None)
    reason = serializers.ChoiceField(Report.Reason.choices)
    details = serializers.CharField(max_length=500, allow_blank=True, default="")

    def validate(self, data):
        if data["kind"] in (Report.Kind.REVIEW, Report.Kind.TIER_LIST) and not data["object_id"]:
            raise serializers.ValidationError({"object_id": ["Précise le contenu signalé."]})
        return data


class BlockInput(serializers.Serializer):
    handle = serializers.CharField(max_length=40)
