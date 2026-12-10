from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import serializers, status
from rest_framework.exceptions import NotFound, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from catalog.lists import ensure_company
from catalog.models import Platform
from catalog.serializers import CompanySerializer, GameSerializer, PlatformSerializer, precision_name
from catalog.upcoming import sync_if_needed

from . import services
from .models import CollectionItem, FollowedCompany, FollowedPlatform, Review, TierList, WishlistItem
from .serializers import (
    CollectionInput,
    CollectionItemSerializer,
    ReviewInput,
    ReviewSerializer,
    TierListInput,
    TierListSerializer,
    WishInput,
    WishlistItemSerializer,
)

MAX_BATCH = 500


class ItemsView(APIView):
    """GET : toutes les lignes. POST : {"items": [...]}, création ou mise à jour en lot.

    Les identifiants viennent du client ; renvoyer deux fois le même lot est sans effet.
    """

    model = input_class = output_class = None

    def get(self, request):
        return self.output(services.live(self.model, request.user))

    def post(self, request):
        items = request.data.get("items") if isinstance(request.data, dict) else None
        if not isinstance(items, list) or not 1 <= len(items) <= MAX_BATCH:
            raise ValidationError({"items": [f"Liste de 1 à {MAX_BATCH} éléments attendue."]})
        data = self.input_class(data=items, many=True)
        data.is_valid(raise_exception=True)
        self.save(request.user, data.validated_data)
        # Les lignes perdantes (supprimées ou en double) sont absentes de la réponse.
        saved = services.live(self.model, request.user).filter(pk__in=[e["id"] for e in data.validated_data])
        return self.output(saved)

    def output(self, rows):
        return Response(self.output_class(rows, many=True).data)

    def save(self, user, entries):
        services.upsert(self.model, user, entries)


class ItemView(APIView):
    """DELETE, avec `modified_at` facultatif pour une suppression faite hors ligne."""

    model = None

    def delete(self, request, pk):
        when = request.query_params.get("modified_at")
        when = serializers.DateTimeField().run_validation(when) if when else timezone.now()
        services.delete(self.model, request.user, pk, when)
        return Response(status=status.HTTP_204_NO_CONTENT)


class CollectionView(ItemsView):
    model, input_class, output_class = CollectionItem, CollectionInput, CollectionItemSerializer


class CollectionItemView(ItemView):
    model = CollectionItem


class WishlistView(ItemsView):
    model, input_class, output_class = WishlistItem, WishInput, WishlistItemSerializer


class WishlistItemView(ItemView):
    model = WishlistItem


class ReviewsView(ItemsView):
    model, input_class, output_class = Review, ReviewInput, ReviewSerializer

    def save(self, user, entries):
        services.upsert_reviews(user, entries)


class ReviewView(ItemView):
    model = Review


class TierListsView(ItemsView):
    model, input_class, output_class = TierList, TierListInput, TierListSerializer

    def save(self, user, entries):
        services.upsert_tier_lists(user, entries)

    def output(self, rows):
        rows = list(rows)
        return Response(TierListSerializer(rows, many=True, context=TierListSerializer.context_for(rows)).data)


class TierListView(ItemView):
    model = TierList


class StatsView(APIView):
    def get(self, request):
        return Response(services.stats(request.user))


class FollowsView(APIView):
    def get(self, request):
        companies = request.user.followedcompany_set.select_related("company").order_by("company__name")
        platforms = request.user.followedplatform_set.select_related("platform").order_by("platform__name")
        return Response(
            {
                "companies": CompanySerializer([f.company for f in companies], many=True).data,
                "platforms": PlatformSerializer([f.platform for f in platforms], many=True).data,
            }
        )


class FollowCompanyView(APIView):
    def put(self, request, pk):
        company = ensure_company(pk)
        if not company:
            raise NotFound("Studio introuvable.")
        FollowedCompany.objects.get_or_create(user=request.user, company=company)
        sync_if_needed(company)
        return Response(status=status.HTTP_204_NO_CONTENT)

    def delete(self, request, pk):
        FollowedCompany.objects.filter(user=request.user, company_id=pk).delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class FollowPlatformView(APIView):
    def put(self, request, pk):
        platform = get_object_or_404(Platform, pk=pk)
        FollowedPlatform.objects.get_or_create(user=request.user, platform=platform)
        sync_if_needed(platform)
        return Response(status=status.HTTP_204_NO_CONTENT)

    def delete(self, request, pk):
        FollowedPlatform.objects.filter(user=request.user, platform_id=pk).delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class PlanningView(APIView):
    def get(self, request):
        sections = services.planning(request.user)
        return Response({name: [self.entry(e) for e in entries] for name, entries in sections.items()})

    def entry(self, entry):
        return {
            "game": GameSerializer(entry["game"]).data,
            "date": entry["date"],
            "precision": precision_name(entry["precision"]),
            "platforms": PlatformSerializer(entry["platforms"], many=True).data,
            "reasons": entry["reasons"],
        }
