from datetime import timedelta
from uuid import uuid4

import pytest
from django.core import mail
from django.utils import timezone
from rest_framework.test import APIClient

from accounts import handles
from accounts.models import User, UserProfile
from catalog.models import Game, Platform
from community.models import Block, Report
from library.models import CollectionItem, Review, TierList

pytestmark = pytest.mark.django_db
URL = "/api/v1/"


def account(email, handle, public=True, **settings):
    user = User.objects.create_user(email, "mot-de-passe-solide-1", handle=handle)
    UserProfile.objects.create(
        user=user, is_public=public, rules_accepted_at=timezone.now() if public else None, **settings
    )
    return user


def signed_in(user):
    client = APIClient()
    client.force_authenticate(user)
    return client


@pytest.fixture
def owner():
    user = account("owner@example.com", "luna", show_collection=True)
    switch = Platform.objects.create(pk=130, name="Switch")
    zelda = Game.objects.create(pk=1, name="Zelda", game_type=0)
    Game.objects.create(pk=2, name="Mario", game_type=0)
    for game in (1, 2):
        CollectionItem.objects.create(user=user, game_id=game, platform=switch, format="physique")
    Review.objects.create(user=user, game=zelda, score=18, text="Superbe.", top_rank=1)
    Review.objects.create(user=user, game_id=2, score=12, text="Espèce de connard.")
    tiers = [{"name": n, "game_ids": [1] if n == "S" else []} for n in "SABCD"]
    TierList.objects.create(user=user, title="Nintendo", tiers=tiers, unranked_ids=[2])
    return user


@pytest.fixture
def viewer():
    return account("viewer@example.com", "max")


def test_handle_rules():
    assert handles.problem("luna_92") is None and handles.problem("jean.dupont") is None
    for bad in ("ab", "a" * 21, "jean..dupont", ".luna", "luna.", "lüna", "a b", "Admin", "admin", "connard92", "sale_pute"):
        assert handles.problem(handles.normalize(bad)), bad
    assert handles.problem("dispute") is None and handles.problem("violette") is None
    assert handles.normalize(" @Luna ") == "luna"


def test_register_with_handle():
    api = APIClient()
    created = api.post(URL + "auth/register", {"email": "n@example.com", "password": "mot-de-passe-solide-1", "handle": "@Neo"}, format="json")
    assert created.status_code == 201 and User.objects.get(email="n@example.com").handle == "neo"
    taken = api.post(URL + "auth/register", {"email": "m@example.com", "password": "mot-de-passe-solide-1", "handle": "NEO"}, format="json")
    assert taken.status_code == 400 and "handle" in taken.data


def test_choose_handle_and_go_public(client, user, owner):
    assert client.get(URL + "me").data["handle"] is None
    assert client.patch(URL + "me", {"handle": "luna"}, format="json").status_code == 400
    assert client.patch(URL + "me", {"is_public": True}, format="json").status_code == 400  # pas de pseudo
    assert client.patch(URL + "me", {"handle": "Sol"}, format="json").data["handle"] == "sol"
    assert client.patch(URL + "me", {"handle": "sol"}, format="json").status_code == 200  # le sien
    assert client.patch(URL + "me", {"is_public": True}, format="json").status_code == 400  # règles
    data = client.patch(URL + "me", {"is_public": True, "accept_rules": True}, format="json").data
    assert data["is_public"] and data["rules_accepted"] and data["show_collection"] is False


def test_public_profile_respects_choices(owner, viewer):
    data = APIClient().get(URL + "users/LUNA").data
    assert data["handle"] == "luna"
    assert [r["game"]["name"] for r in data["reviews"]] == ["Zelda", "Mario"]
    assert data["reviews"][1]["text"] == ""  # injure filtrée
    assert [r["top_rank"] for r in data["top"]] == [1]
    assert data["tier_lists"][0]["tiers"][0]["games"][0]["name"] == "Zelda"
    assert len(data["collection"]) == 2
    UserProfile.objects.filter(user=owner).update(show_collection=False, show_reviews=False)
    data = signed_in(viewer).get(URL + "users/luna").data
    assert "collection" not in data and "reviews" not in data and "tier_lists" in data


def test_private_suspended_and_unknown_profiles_are_hidden(owner):
    api = APIClient()
    assert api.get(URL + "users/inconnu").status_code == 404
    UserProfile.objects.filter(user=owner).update(public_suspended=True)
    assert api.get(URL + "users/luna").status_code == 404
    assert api.get("/u/luna").status_code == 404
    UserProfile.objects.filter(user=owner).update(public_suspended=False, is_public=False)
    assert api.get(URL + "users/luna").status_code == 404


def test_web_profile(owner):
    html = APIClient().get("/u/luna").content.decode()
    assert "@luna" in html and "Superbe." in html and "connard" not in html and "noindex" in html


def test_block_hides_both_ways_in_app(owner, viewer):
    luna, max_ = signed_in(owner), signed_in(viewer)
    assert max_.post(URL + "blocks", {"handle": "luna"}, format="json").status_code == 201
    assert max_.get(URL + "users/luna").status_code == 404
    UserProfile.objects.filter(user=viewer).update(is_public=True)
    assert luna.get(URL + "users/max").status_code == 404
    assert luna.get(URL + "users/luna").status_code == 200  # son propre profil
    assert max_.get(URL + "blocks").data == [{"handle": "luna"}]
    assert max_.delete(URL + "blocks/luna").status_code == 204
    assert max_.get(URL + "users/luna").status_code == 200
    assert max_.post(URL + "blocks", {"handle": "max"}, format="json").status_code == 404


def test_report_notifies_and_hides_after_three_reporters(owner, viewer, settings):
    settings.CONTACT_EMAIL = "modo@example.com"
    review = Review.objects.get(game_id=1)
    body = {"handle": "luna", "kind": "review", "object_id": str(review.pk), "reason": "offensive"}
    client = signed_in(viewer)
    assert client.post(URL + "reports", body, format="json").status_code == 201
    assert client.post(URL + "reports", body, format="json").status_code == 201  # doublon ignoré
    assert Report.objects.count() == 1 and "Zelda" in Report.objects.get().snapshot
    assert len(mail.outbox) == 1
    for index in range(2):
        signed_in(account(f"r{index}@example.com", f"rep{index}")).post(URL + "reports", body, format="json")
    review.refresh_from_db()
    assert review.moderated
    assert [r["game"]["name"] for r in client.get(URL + "users/luna").data["reviews"]] == ["Mario"]
    # L'auteur le voit toujours dans ses propres avis.
    assert len(signed_in(owner).get(URL + "reviews").data) == 2


def test_report_validation(owner, viewer):
    client = signed_in(viewer)
    base = {"handle": "luna", "reason": "spam"}
    assert client.post(URL + "reports", {**base, "kind": "review"}, format="json").status_code == 400
    assert client.post(URL + "reports", {**base, "kind": "review", "object_id": str(uuid4())}, format="json").status_code == 404
    assert client.post(URL + "reports", {**base, "kind": "profile", "handle": "max"}, format="json").status_code == 404
    assert client.post(URL + "reports", {**base, "kind": "profile"}, format="json").status_code == 201
    assert APIClient().post(URL + "reports", {**base, "kind": "profile"}, format="json").status_code == 401


def test_moderation_actions(owner, viewer):
    from community import services

    client = signed_in(viewer)
    client.post(URL + "reports", {"handle": "luna", "kind": "handle", "reason": "offensive"}, format="json")
    report = Report.objects.get()
    services.hide(report)
    services.resolve([report], Report.Status.ACTIONED)
    owner.refresh_from_db()
    assert owner.handle is None and not UserProfile.objects.get(user=owner).is_public
    assert Report.objects.get().status == "actioned"
    tier_list = TierList.objects.get()
    report = Report.objects.create(reporter=viewer, target=owner, kind="tierlist", object_id=tier_list.pk, reason="spam")
    services.hide(report)
    services.restore(report)
    tier_list.refresh_from_db()
    assert not tier_list.moderated


def test_app_site_association(client, settings):
    settings.APPLE_TEAM_ID, settings.APPLE_BUNDLE_ID = "TEAM", "be.example.app"
    data = client.get("/.well-known/apple-app-site-association").json()
    assert data["applinks"]["details"][0]["appIDs"] == ["TEAM.be.example.app"]


def test_handle_can_change_once_every_30_days(client, user):
    from datetime import timedelta
    from unittest import mock

    assert client.patch(URL + "me", {"handle": "sol"}, format="json").data["handle_change_available_at"] is None
    # Le premier changement après le choix est libre (faute de frappe).
    data = client.patch(URL + "me", {"handle": "soleil"}, format="json").data
    assert data["handle"] == "soleil" and data["handle_change_available_at"]
    refused = client.patch(URL + "me", {"handle": "lune"}, format="json")
    assert refused.status_code == 400 and "Prochain changement" in refused.data["handle"][0]
    # Renvoyer le même pseudo avec d'autres réglages reste possible.
    assert client.patch(URL + "me", {"handle": "soleil", "show_collection": True}, format="json").status_code == 200
    later = timezone.now() + timedelta(days=31)
    with mock.patch("django.utils.timezone.now", return_value=later):
        assert client.patch(URL + "me", {"handle": "lune"}, format="json").data["handle"] == "lune"
