from django.contrib import admin

from .models import Company, Franchise, Game, Genre, Platform, Theme


@admin.register(Game)
class GameAdmin(admin.ModelAdmin):
    list_display = ("name", "first_release_date", "details_synced_at")
    search_fields = ("name",)
    raw_id_fields = ("franchises", "main_franchise")


admin.site.register([Company, Franchise, Genre, Platform, Theme])
