from django.contrib import admin

from .models import User, UserProfile


class ProfileInline(admin.StackedInline):
    model = UserProfile
    fields = ("is_public", "public_suspended", "show_reviews", "show_tier_lists", "show_collection", "rules_accepted_at")
    readonly_fields = ("rules_accepted_at",)
    can_delete = False


@admin.register(User)
class UserAdmin(admin.ModelAdmin):
    list_display = ("email", "handle", "is_active", "is_staff", "date_joined")
    search_fields = ("email", "handle")
    exclude = ("password", "apple_refresh_token")
    readonly_fields = ("handle_changed_at",)
    inlines = [ProfileInline]
