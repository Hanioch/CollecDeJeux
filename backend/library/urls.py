from django.urls import path

import catalog.urls  # noqa: F401  (déclare le convertisseur « id »)

from . import views

urlpatterns = [
    path("collection", views.CollectionView.as_view()),
    path("collection/<uuid:pk>", views.CollectionItemView.as_view()),
    path("wishlist", views.WishlistView.as_view()),
    path("wishlist/<uuid:pk>", views.WishlistItemView.as_view()),
    path("reviews", views.ReviewsView.as_view()),
    path("reviews/<uuid:pk>", views.ReviewView.as_view()),
    path("tierlists", views.TierListsView.as_view()),
    path("tierlists/<uuid:pk>", views.TierListView.as_view()),
    path("stats", views.StatsView.as_view()),
    path("follows", views.FollowsView.as_view()),
    path("follows/companies/<id:pk>", views.FollowCompanyView.as_view()),
    path("follows/platforms/<id:pk>", views.FollowPlatformView.as_view()),
    path("planning", views.PlanningView.as_view()),
]
