import pytest
from django.core.cache import cache
from rest_framework.test import APIClient

from accounts.models import User


@pytest.fixture(autouse=True)
def clean_cache(request):
    """Le cache est en base : il porte aussi les compteurs de limitation."""
    if request.node.get_closest_marker("django_db"):
        request.getfixturevalue("db")
        cache.clear()


@pytest.fixture
def user(db):
    return User.objects.create_user("a@example.com", "mot-de-passe-solide-1", email_verified=True)


@pytest.fixture
def client(user):
    client = APIClient()
    client.force_authenticate(user)
    return client


@pytest.fixture
def other_client(db):
    client = APIClient()
    client.force_authenticate(User.objects.create_user("b@example.com", "mot-de-passe-solide-2", email_verified=True))
    return client
