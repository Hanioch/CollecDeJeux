from rest_framework import status
from rest_framework.exceptions import APIException
from rest_framework.views import exception_handler as drf_handler

from catalog.igdb import IgdbError
from catalog.services import GameNotFound


class CatalogUnavailable(APIException):
    status_code = status.HTTP_503_SERVICE_UNAVAILABLE
    default_detail = "Le catalogue est momentanément indisponible."
    default_code = "catalog_unavailable"


class UnknownGame(APIException):
    status_code = status.HTTP_404_NOT_FOUND
    default_detail = "Jeu introuvable."
    default_code = "not_found"


def exception_handler(error, context):
    if isinstance(error, IgdbError):
        error = CatalogUnavailable()
    elif isinstance(error, GameNotFound):
        error = UnknownGame()
    response = drf_handler(error, context)
    # Codes que les apps reconnaissent pour afficher le bon écran.
    if response is not None and (isinstance(error, CatalogUnavailable) or getattr(error, "expose_code", False)):
        response.data["code"] = error.default_code
        if email := getattr(error, "email", None):
            response.data["email"] = email
    return response
