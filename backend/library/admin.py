from django.contrib import admin

from .models import CollectionItem, FollowedCompany, FollowedPlatform, Review, TierList, WishlistItem


@admin.register(CollectionItem)
class CollectionItemAdmin(admin.ModelAdmin):
    list_display = ("game", "platform", "status", "user")
    list_filter = ("status", "format")
    raw_id_fields = ("game", "user")


admin.site.register([WishlistItem, Review, TierList, FollowedCompany, FollowedPlatform])
