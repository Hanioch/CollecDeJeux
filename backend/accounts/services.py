import logging
import secrets
from datetime import timedelta

from django.contrib.auth.hashers import check_password, make_password
from django.core.mail import send_mail
from django.db.models import F
from django.utils import timezone

from .models import PasswordResetCode, User, VerificationCode

CODE_LIFETIME = timedelta(minutes=15)
CODE_COOLDOWN = timedelta(minutes=1)
MAX_ATTEMPTS = 5
# Une inscription jamais confirmée libère son adresse et son pseudo au bout d'une semaine.
UNVERIFIED_LIFETIME = timedelta(days=7)
logger = logging.getLogger(__name__)


def _send_code(model, user, subject, body):
    """Un nouveau code au plus par minute. Le texte reçoit le code à la place de {code}."""
    now = timezone.now()
    if model.objects.filter(user=user, created_at__gt=now - CODE_COOLDOWN).exists():
        return
    code = f"{secrets.randbelow(10**8):08d}"
    model.objects.update_or_create(user=user, defaults={"code_hash": make_password(code), "created_at": now, "attempts": 0})
    try:
        send_mail(subject, body.format(code=code), None, [user.email])
    except OSError:  # Les erreurs SMTP en héritent.
        logger.exception("Envoi du code impossible (%s)", model.__name__)


def _user_for_code(model, email, code):
    """Utilisateur si le code est bon, sinon None. Chaque essai est compté avant d'être vérifié."""
    valid = model.objects.filter(
        user__email=email, created_at__gt=timezone.now() - CODE_LIFETIME, attempts__lt=MAX_ATTEMPTS
    )
    if not valid.update(attempts=F("attempts") + 1):
        return None
    entry = model.objects.select_related("user").get(user__email=email)
    return entry.user if check_password(code, entry.code_hash) else None


def send_reset_code(email):
    """Silencieux si le compte n'existe pas, pour ne pas révéler qui est inscrit."""
    user = User.objects.filter(email=email, is_active=True).first()
    if user:
        _send_code(
            PasswordResetCode,
            user,
            "Ton code de réinitialisation",
            "Ton code : {code}\n\nIl est valable 15 minutes. "
            "Si tu n'as rien demandé, ignore ce message : ton mot de passe ne change pas.",
        )


def user_for_reset_code(email, code):
    return _user_for_code(PasswordResetCode, email, code)


def send_verification_code(user):
    if user.is_active and not user.email_verified:
        _send_code(
            VerificationCode,
            user,
            "Ton code de confirmation Collessio",
            "Bienvenue sur Collessio !\n\nTon code de confirmation : {code}\n\nIl est valable 15 minutes. "
            "Si tu n'as pas créé de compte, ignore ce message.",
        )


def resend_verification_code(email):
    """Silencieux si le compte n'existe pas ou est déjà vérifié."""
    user = User.objects.filter(email=email).first()
    if user:
        send_verification_code(user)


def verify_email(email, code):
    """Utilisateur vérifié si le code est bon, sinon None."""
    user = _user_for_code(VerificationCode, email, code)
    if user:
        mark_verified(user)
    return user


def mark_verified(user):
    if not user.email_verified:
        user.email_verified = True
        user.save(update_fields=["email_verified"])
    VerificationCode.objects.filter(user=user).delete()


def purge_unverified():
    """Supprime les inscriptions jamais confirmées. Renvoie leur nombre."""
    old = User.objects.filter(email_verified=False, date_joined__lt=timezone.now() - UNVERIFIED_LIFETIME)
    return old.delete()[1].get(User._meta.label, 0)
