from django.urls import path, register_converter
from django.urls.converters import IntConverter

from . import views


class IdConverter(IntConverter):
    """Identifiant qui tient dans une colonne : au-delà, 404 plutôt qu'une erreur SQL."""

    regex = "[0-9]{1,10}"


register_converter(IdConverter, "id")

urlpatterns = [
    path("genres", views.GenresView.as_view()),
    path("genres/<id:pk>/games", views.GenreGamesView.as_view()),
    path("themes/<id:pk>/games", views.ThemeGamesView.as_view()),
    path("platforms", views.PlatformsView.as_view()),
    path("platforms/<id:pk>/games", views.PlatformGamesView.as_view()),
    path("search/games", views.SearchGamesView.as_view()),
    path("search/companies", views.SearchCompaniesView.as_view()),
    path("games/<id:pk>", views.GameView.as_view()),
    path("companies/<id:pk>", views.CompanyView.as_view()),
    path("franchises/<id:pk>", views.FranchiseView.as_view()),
    path("news", views.NewsView.as_view()),
]
