from django.urls import path

from . import views, web

urlpatterns = [
    path("auth/register", views.RegisterView.as_view()),
    path("auth/login", views.LoginView.as_view()),
    path("auth/refresh", views.RefreshView.as_view()),
    path("auth/logout", views.LogoutView.as_view()),
    path("auth/apple", views.AppleView.as_view()),
    path("auth/verify", views.VerifyView.as_view()),
    path("auth/verify/resend", views.ResendView.as_view()),
    path("auth/password-reset", views.ResetRequestView.as_view()),
    path("auth/password-reset/check", views.ResetCheckView.as_view()),
    path("auth/password-reset/confirm", views.ResetConfirmView.as_view()),
    path("me", views.MeView.as_view()),
    # Site web : même chose, avec le jeton de renouvellement dans un cookie.
    path("auth/web/register", web.RegisterView.as_view()),
    path("auth/web/login", web.LoginView.as_view()),
    path("auth/web/refresh", web.RefreshView.as_view()),
    path("auth/web/logout", web.LogoutView.as_view()),
    path("auth/web/verify", web.VerifyView.as_view()),
    path("auth/web/password-reset/confirm", web.LegacyResetConfirmView.as_view()),
]
