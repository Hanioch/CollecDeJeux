from pathlib import Path

from django.conf import settings
from django.http import FileResponse, Http404, JsonResponse
from django.shortcuts import render
from django.views.decorators.cache import cache_control
from django.views.decorators.http import require_GET

FONT = Path(__file__).resolve().parent / "fonts" / "Manrope.ttf"
# Date de la dernière modification du texte des pages légales.
UPDATED = "3 décembre 2026"


def context(title, **extra):
    return {
        "title": title,
        "contact": settings.CONTACT_EMAIL,
        "publisher": settings.PUBLISHER_NAME,
        "updated": UPDATED,
        **extra,
    }


def page(template, title):
    @require_GET
    def view(request):
        return render(request, f"pages/{template}.html", context(title))

    return view


@require_GET
def profile(request, handle):
    """Profil public, lisible sans l'app. Les blocages ne s'appliquent que dans l'app (connectée)."""
    from community import services

    user = services.visible_owner(handle)
    if not user:
        raise Http404
    data = services.profile_data(user)
    for review in data.get("reviews", []):
        review.public_text = services.clean_text(review.text)
    return render(request, "pages/profile.html", context(f"@{user.handle}", profile=data))


@require_GET
def app_site_association(request):
    """Liens universels : /u/pseudo ouvre le profil dans l'app quand elle est installée."""
    app = f"{settings.APPLE_TEAM_ID}.{settings.APPLE_BUNDLE_ID}"
    return JsonResponse(
        {"applinks": {"details": [{"appIDs": [app], "components": [{"/": "/u/*", "comment": "Profils publics"}]}]}}
    )


@require_GET
@cache_control(public=True, max_age=365 * 24 * 3600, immutable=True)
def font(request):
    return FileResponse(FONT.open("rb"), content_type="font/ttf")
