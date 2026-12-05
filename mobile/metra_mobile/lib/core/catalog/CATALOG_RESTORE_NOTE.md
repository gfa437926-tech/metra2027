# Catalog restore note

Hourly and daily catalogues were restored with server-aligned bounds on commit 72a84ed.

Local catalogues (agricultural, hourlyclimate, rainfall, soil, faultequipment, faulttelecom, faultit) were temporarily emptied during emergency recovery.

**Required action:** restore full content from commit `51fbf330d2cdb1d46eb25f436af1e7a73f68942f` path `mobile/metra_mobile/lib/core/catalog/observation_field_catalogs.dart`, then re-apply bounds patches:

- daily minHumidity maximum: 99
- daily maxGustSpeed: integer 0-36
- daily maxHumidityTime / minHumidityTime: decimal 0-23.9
- hourly cover12, cover123, pressureShape: choice 0-8

Full patched file is available in the agent workspace at `artifacts/observation_field_catalogs.dart` (SHA256 25f7c239e3dfa34a53701ae617630cbbf299e21dbb921fe45a709111758dddd4).

```bash
git show 51fbf330:mobile/metra_mobile/lib/core/catalog/observation_field_catalogs.dart > mobile/metra_mobile/lib/core/catalog/observation_field_catalogs.dart
# apply bounds patches, then:
git add mobile/metra_mobile/lib/core/catalog/observation_field_catalogs.dart
git commit -m "fix(flutter): restore full 174-row catalogues with server bounds"
git push
```
