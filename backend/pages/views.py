from pathlib import Path

from django.conf import settings
from django.http import FileResponse
from django.shortcuts import render
from django.views.decorators.cache import cache_control
from django.views.decorators.http import require_GET

FONT = Path(__file__).resolve().parent / "fonts" / "Manrope.ttf"
# Date de la dernière modification du texte des pages légales.
UPDATED = "3 décembre 2026"


def page(template, title):
    @require_GET
    def view(request):
        return render(
            request,
            f"pages/{template}.html",
            {
                "title": title,
                "contact": settings.CONTACT_EMAIL,
                "publisher": settings.PUBLISHER_NAME,
                "updated": UPDATED,
            },
        )

    return view


@require_GET
@cache_control(public=True, max_age=365 * 24 * 3600, immutable=True)
def font(request):
    return FileResponse(FONT.open("rb"), content_type="font/ttf")
