import logging
import secrets
from datetime import timedelta

from django.contrib.auth.hashers import check_password, make_password
from django.core.mail import send_mail
from django.db.models import F
from django.utils import timezone

from .models import PasswordResetCode, User

CODE_LIFETIME = timedelta(minutes=15)
CODE_COOLDOWN = timedelta(minutes=1)
MAX_ATTEMPTS = 5
logger = logging.getLogger(__name__)


def send_reset_code(email):
    """Silencieux si le compte n'existe pas, pour ne pas révéler qui est inscrit."""
    user = User.objects.filter(email=email, is_active=True).first()
    now = timezone.now()
    if not user or PasswordResetCode.objects.filter(user=user, created_at__gt=now - CODE_COOLDOWN).exists():
        return
    code = f"{secrets.randbelow(10**8):08d}"
    PasswordResetCode.objects.update_or_create(
        user=user, defaults={"code_hash": make_password(code), "created_at": now, "attempts": 0}
    )
    try:
        send_mail(
            "Ton code de réinitialisation",
            f"Ton code : {code}\n\nIl est valable 15 minutes. "
            "Si tu n'as rien demandé, ignore ce message : ton mot de passe ne change pas.",
            None,
            [user.email],
        )
    except OSError:  # Les erreurs SMTP en héritent.
        logger.exception("Envoi du code de réinitialisation impossible")


def user_for_reset_code(email, code):
    """Utilisateur si le code est bon, sinon None. Chaque essai est compté avant d'être vérifié."""
    valid = PasswordResetCode.objects.filter(
        user__email=email, created_at__gt=timezone.now() - CODE_LIFETIME, attempts__lt=MAX_ATTEMPTS
    )
    if not valid.update(attempts=F("attempts") + 1):
        return None
    reset = PasswordResetCode.objects.select_related("user").get(user__email=email)
    return reset.user if check_password(code, reset.code_hash) else None
