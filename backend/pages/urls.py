from django.urls import path

from . import views

urlpatterns = [
    path("", views.page("home", "Collessio"), name="home"),
    path("confidentialite", views.page("privacy", "Confidentialité"), name="privacy"),
    path("assistance", views.page("support", "Assistance"), name="support"),
    path("suppression-du-compte", views.page("deletion", "Suppression du compte"), name="deletion"),
    path("manrope.ttf", views.font, name="font"),
]
