from django.urls import path, re_path

from . import views

urlpatterns = [
    path("", views.page("home", "Collessio"), name="home"),
    path("confidentialite", views.page("privacy", "Confidentialité"), name="privacy"),
    path("assistance", views.page("support", "Assistance"), name="support"),
    path("suppression-du-compte", views.page("deletion", "Suppression du compte"), name="deletion"),
    path("regles", views.page("rules", "Règles de la communauté"), name="rules"),
    path("u/<str:handle>", views.profile, name="profile"),
    path(".well-known/apple-app-site-association", views.app_site_association),
    path("manrope.ttf", views.font, name="font"),
    # L'app web : toutes ses adresses renvoient la même page, qui affiche le bon écran.
    re_path(r"^app(?:/.*)?$", views.web_app, name="web_app"),
]
