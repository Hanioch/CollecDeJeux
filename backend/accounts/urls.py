from django.urls import path

from . import views

urlpatterns = [
    path("auth/register", views.RegisterView.as_view()),
    path("auth/login", views.LoginView.as_view()),
    path("auth/refresh", views.RefreshView.as_view()),
    path("auth/logout", views.LogoutView.as_view()),
    path("auth/apple", views.AppleView.as_view()),
    path("auth/password-reset", views.ResetRequestView.as_view()),
    path("auth/password-reset/confirm", views.ResetConfirmView.as_view()),
    path("me", views.MeView.as_view()),
]
