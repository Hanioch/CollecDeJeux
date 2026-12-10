from django.contrib import admin, messages

from . import services
from .models import Block, Report


@admin.register(Report)
class ReportAdmin(admin.ModelAdmin):
    list_display = ("created_at", "kind", "target_handle", "reason", "status", "reporter_handle")
    list_filter = ("status", "kind", "reason")
    search_fields = ("target__handle", "target__email", "snapshot", "details")
    readonly_fields = (
        "reporter", "target", "kind", "object_id", "reason", "details", "snapshot", "created_at", "resolved_at",
    )
    fields = readonly_fields + ("status",)
    actions = ["hide_content", "dismiss", "restore_content"]

    @admin.display(description="visé")
    def target_handle(self, report):
        return f"@{report.target.handle}" if report.target.handle else report.target.email

    @admin.display(description="signalé par")
    def reporter_handle(self, report):
        return report.reporter and (report.reporter.handle or report.reporter.email)

    @admin.action(description="Retirer le contenu (avis, tier list masqués ; pseudo libéré ; profil suspendu)")
    def hide_content(self, request, queryset):
        for report in queryset:
            services.hide(report)
        services.resolve(queryset, Report.Status.ACTIONED)
        self.message_user(request, "Contenu retiré du profil public.", messages.SUCCESS)

    @admin.action(description="Classer sans suite")
    def dismiss(self, request, queryset):
        services.resolve(queryset, Report.Status.DISMISSED)
        self.message_user(request, "Signalements classés.", messages.SUCCESS)

    @admin.action(description="Rétablir le contenu (après un masquage automatique ou une erreur)")
    def restore_content(self, request, queryset):
        for report in queryset:
            services.restore(report)
        services.resolve(queryset, Report.Status.DISMISSED)
        self.message_user(request, "Contenu rétabli.", messages.SUCCESS)

    def has_add_permission(self, request):
        return False


@admin.register(Block)
class BlockAdmin(admin.ModelAdmin):
    list_display = ("blocker", "blocked", "created_at")
    search_fields = ("blocker__handle", "blocked__handle")

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False
