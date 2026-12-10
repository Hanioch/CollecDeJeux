from django.urls import path

from . import views

urlpatterns = [
    path("users/<str:handle>", views.PublicProfileView.as_view()),
    path("reports", views.ReportsView.as_view()),
    path("blocks", views.BlocksView.as_view()),
    path("blocks/<str:handle>", views.BlockView.as_view()),
]
