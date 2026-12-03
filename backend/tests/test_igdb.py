import threading
import time
from datetime import timedelta

import pytest
from django.db import connection
from django.utils import timezone

from catalog import igdb
from catalog.models import IgdbSlot, IgdbState

# Le limiteur valide ses écritures : pas de transaction englobante.
pytestmark = pytest.mark.django_db(transaction=True)


class Response:
    def __init__(self, status=200, data=None):
        self.status_code, self._data, self.text = status, data, ""

    def json(self):
        return self._data

    def raise_for_status(self):
        pass


@pytest.fixture(autouse=True)
def setup(settings):
    settings.TWITCH_CLIENT_ID, settings.TWITCH_CLIENT_SECRET = "id", "secret"
    for pk in range(1, igdb.MAX_CONCURRENT + 1):
        IgdbSlot.objects.update_or_create(pk=pk, defaults={"leased_until_ms": 0})
    IgdbState.objects.update_or_create(
        pk=1,
        defaults={"access_token": "old", "token_expires_at": timezone.now() + timedelta(days=30), "next_request_ms": 0},
    )


@pytest.fixture
def no_wait(monkeypatch):
    monkeypatch.setattr(igdb, "INTERVAL_MS", 0)
    monkeypatch.setattr(igdb.time, "sleep", lambda _: None)


def replies(monkeypatch, *responses):
    queue, calls = list(responses), []

    def post(url, **kwargs):
        calls.append((url, kwargs))
        return queue.pop(0)

    monkeypatch.setattr(igdb.requests, "post", post)
    return calls


def test_token_renewed_after_401(monkeypatch, no_wait):
    calls = replies(
        monkeypatch, Response(401), Response(data={"access_token": "new", "expires_in": 9999999}), Response(data=[1])
    )
    assert igdb.query("games", "fields name;") == [1]
    assert calls[2][1]["headers"]["Authorization"] == "Bearer new"
    assert IgdbState.objects.get().access_token == "new"
    assert not IgdbSlot.objects.filter(leased_until_ms__gt=0).exists()


def test_retry_after_429(monkeypatch, no_wait):
    replies(monkeypatch, Response(429), Response(data=[2]))
    assert igdb.query("games", "") == [2]


def test_bad_request_is_not_retried(monkeypatch, no_wait):
    calls = replies(monkeypatch, Response(400))
    with pytest.raises(igdb.IgdbError):
        igdb.query("games", "")
    assert len(calls) == 1


def test_missing_credentials(settings):
    IgdbState.objects.update(access_token="")
    settings.TWITCH_CLIENT_ID = ""
    with pytest.raises(igdb.IgdbError, match="TWITCH_CLIENT_ID"):
        igdb.query("games", "")


def test_multiquery_body_and_result(monkeypatch, no_wait):
    calls = replies(monkeypatch, Response(data=[{"name": "a", "result": [{"id": 1}]}]))
    result = igdb.multiquery({"a": ("games", "fields name;"), "b": ("genres", "fields name;")})
    assert result == {"a": [{"id": 1}], "b": []}
    assert b'query games "a" { fields name; };' in calls[0][1]["data"]


def run_parallel(monkeypatch, count, duration):
    """Un fil par requête, chacun avec sa connexion, comme autant de processus."""
    starts, active, peak, errors, lock = [], 0, 0, [], threading.Lock()

    def post(url, **kwargs):
        nonlocal active, peak
        with lock:
            starts.append(time.monotonic())
            active += 1
            peak = max(peak, active)
        time.sleep(duration)
        with lock:
            active -= 1
        return Response(data=[])

    def work():
        try:
            igdb.query("games", "")
        except Exception as error:
            errors.append(error)
        finally:
            connection.close()

    monkeypatch.setattr(igdb.requests, "post", post)
    threads = [threading.Thread(target=work) for _ in range(count)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert not errors
    assert len(starts) == count
    return sorted(starts), peak


def test_four_requests_per_second(monkeypatch):
    starts, _ = run_parallel(monkeypatch, count=12, duration=0)
    # Tolérance pour la gigue du réveil des fils.
    assert all(b - a >= 0.9 for a, b in zip(starts, starts[4:]))


def test_concurrency_limit(monkeypatch):
    monkeypatch.setattr(igdb, "MAX_CONCURRENT", 2)
    monkeypatch.setattr(igdb, "INTERVAL_MS", 10)
    _, peak = run_parallel(monkeypatch, count=8, duration=0.3)
    assert peak == 2


def test_network_failure_gives_up_and_frees_the_slot(monkeypatch, no_wait):
    calls = []

    def post(url, **kwargs):
        calls.append(url)
        raise igdb.requests.ConnectionError

    monkeypatch.setattr(igdb.requests, "post", post)
    with pytest.raises(igdb.IgdbError, match="ConnectionError"):
        igdb.query("games", "")
    assert len(calls) == igdb.MAX_ATTEMPTS
    assert not IgdbSlot.objects.filter(leased_until_ms__gt=0).exists()


def test_twitch_refusal_hides_the_secret(monkeypatch):
    IgdbState.objects.update(access_token="")
    calls = replies(monkeypatch, Response(data={"message": "invalid client secret"}))
    with pytest.raises(igdb.IgdbError) as failure:
        igdb.query("games", "")
    url, request = calls[0]
    assert request["data"]["client_secret"] == "secret"
    assert "secret" not in url and "secret" not in str(failure.value)
