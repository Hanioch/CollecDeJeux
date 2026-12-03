from django.db import migrations


def create_rows(apps, schema_editor):
    apps.get_model("catalog", "IgdbState").objects.get_or_create(pk=1)
    slot = apps.get_model("catalog", "IgdbSlot")
    for pk in range(1, 9):
        slot.objects.get_or_create(pk=pk)


class Migration(migrations.Migration):
    dependencies = [("catalog", "0001_initial")]
    operations = [migrations.RunPython(create_rows, migrations.RunPython.noop)]
