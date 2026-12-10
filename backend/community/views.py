from django.http import Http404
from rest_framework import status
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts import handles
from accounts.models import User, UserProfile

from . import services
from .models import Block, Report
from .serializers import BlockInput, PublicProfileSerializer, ReportInput


class PublicProfileView(APIView):
    """Profil public. Sans connexion pour le site ; avec, les blocages s'appliquent."""

    permission_classes = [AllowAny]

    def get(self, request, handle):
        user = services.visible_owner(handle, request.user)
        if not user:
            raise Http404
        return Response(PublicProfileSerializer(services.profile_data(user)).data)


class ReportsView(APIView):
    def post(self, request):
        serializer = ReportInput(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        # On peut signaler un profil qu'on a bloqué, pas un profil qui n'est pas public.
        target = User.objects.filter(handle=handles.normalize(data["handle"]), is_active=True).first()
        is_public = UserProfile.objects.filter(user=target, is_public=True).exists() if target else False
        if not target or target.pk == request.user.pk or not (is_public or data["kind"] == Report.Kind.HANDLE):
            raise Http404
        if not services.report(
            request.user, target, data["kind"], data["object_id"], data["reason"], data["details"]
        ):
            raise Http404
        return Response(status=status.HTTP_201_CREATED)


class BlocksView(APIView):
    def get(self, request):
        handles_ = (
            Block.objects.filter(blocker=request.user, blocked__handle__isnull=False)
            .order_by("blocked__handle")
            .values_list("blocked__handle", flat=True)
        )
        return Response([{"handle": h} for h in handles_])

    def post(self, request):
        serializer = BlockInput(data=request.data)
        serializer.is_valid(raise_exception=True)
        if not services.block(request.user, serializer.validated_data["handle"]):
            raise Http404
        return Response(status=status.HTTP_201_CREATED)


class BlockView(APIView):
    def delete(self, request, handle):
        services.unblock(request.user, handle)
        return Response(status=status.HTTP_204_NO_CONTENT)
