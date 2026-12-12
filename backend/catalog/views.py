from django.shortcuts import get_object_or_404
from rest_framework.exceptions import NotFound, ValidationError
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView as BaseAPIView

from . import lists
from .models import Franchise, Genre, Platform
from .serializers import CompanySerializer, GameDetailSerializer, GameSerializer, NewsGameSerializer, PlatformSerializer, translated
from .services import get_game
from .translations import THEMES_FR


class APIView(BaseAPIView):
    """Le catalogue se consulte sans compte : visiteurs du site et de l'app."""

    permission_classes = [AllowAny]


def integer(request, name, default=None, maximum=2**31 - 1):
    value = request.query_params.get(name)
    if value in (None, ""):
        return default
    if not value.isascii() or not value.isdigit() or not 1 <= int(value[:20]) <= maximum:
        raise ValidationError({name: ["Nombre invalide."]})
    return int(value)


def page_number(request):
    return integer(request, "page", 1, maximum=300)


def paged(result, serializer=GameSerializer):
    games, next_page = result
    return Response({"results": serializer(games, many=True).data, "next_page": next_page})


class GenresView(APIView):
    def get(self, request):
        return Response(sorted(translated(Genre.objects.all()), key=lambda g: g["name"]))


class PlatformsView(APIView):
    def get(self, request):
        return Response(PlatformSerializer(Platform.objects.all(), many=True).data)


class SearchGamesView(APIView):
    def get(self, request):
        return paged(lists.search_games(request.query_params.get("q", ""), page_number(request)))


class SearchCompaniesView(APIView):
    def get(self, request):
        companies = lists.search_companies(request.query_params.get("q", ""))
        return Response({"results": CompanySerializer(companies, many=True).data})


class GenreGamesView(APIView):
    def get(self, request, pk):
        get_object_or_404(Genre, pk=pk)
        return paged(lists.genre_games(pk, page_number(request)))


class ThemeGamesView(APIView):
    def get(self, request, pk):
        # Thème sans traduction : jamais affiché dans l'app.
        if pk not in THEMES_FR:
            raise NotFound("Thème introuvable.")
        return paged(lists.theme_games(pk, page_number(request)))


class PlatformGamesView(APIView):
    def get(self, request, pk):
        return paged(lists.platform_games(pk, page_number(request)))


class GameView(APIView):
    def get(self, request, pk):
        return Response(GameDetailSerializer(get_game(pk)).data)


class CompanyView(APIView):
    def get(self, request, pk):
        found = lists.company_page(pk)
        if not found:
            raise NotFound("Studio introuvable.")
        company, roles, games = found
        return Response({**CompanySerializer(company).data, **roles, "games": GameSerializer(games, many=True).data})


class FranchiseView(APIView):
    def get(self, request, pk):
        franchise = get_object_or_404(Franchise, pk=pk)
        games = lists.franchise_games(franchise)
        return Response({"id": pk, "name": franchise.name, "games": GameSerializer(games, many=True).data})


class NewsView(APIView):
    """Sorties dans les genres favoris. `period` : recent (défaut) ou upcoming."""

    def get(self, request):
        period = request.query_params.get("period", "recent")
        if period not in ("recent", "upcoming"):
            raise ValidationError({"period": ["Valeurs possibles : recent, upcoming."]})
        # Sans compte : toutes les sorties, sans filtre de genres.
        genres = (
            Genre.objects.filter(userprofile__user=request.user).values_list("pk", flat=True)
            if request.user.is_authenticated
            else []
        )
        return paged(
            lists.news(list(genres), integer(request, "platform"), period == "upcoming", page_number(request)),
            NewsGameSerializer,
        )
