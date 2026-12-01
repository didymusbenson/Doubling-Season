# Scryfall WebP compatibility (2026-12-01)

Source: Table build 26 checkpoint `410e102276a97597a8b259c981793acc53538318`. The feature branch retains all tablet feedback changes and integrates the shared Tripling Season Scryfall compatibility helpers and v18 candidate catalog. Scryfall's January 1, 2027 retirement of legacy JPEG variants does not remove illustration cropping; the corresponding WebP endpoint is `/art/`.

## Runtime and persisted data

- Normalize recognized legacy Scryfall source/fallback URLs at the Table remote byte-cache and network boundaries. The shared native disk resolver honors old MD5 URL filenames and reverse legacy aliases. Validation, rendering, crop fallback, eviction and retry share canonical transport keys. A corrupt modern cache can be removed without deleting a valid legacy JPEG alias.
- Preserve the exact user-selected artwork URL in saved board, archive, deck/setup, preference and migration payloads. No on-disk schema change or bulk mutation. Custom/local uploads and third-party URLs are not converted. Existing old Ring/Storm stock alias constants are historical recognition keys, not fetch destinations.
- Same face + same rendering variant is equivalent across old and new formats for stack matching, saved preset deduplication and selection highlighting. Credit/printing-set attribution also works across render variants, without borrowing credits from another face or unrelated URL.
- Updated Table's two remaining active Squirrel Girl hardcoded display endpoints to WebP. Other currently selected stock Table crops already use WebP. The shared widget database migrated its legacy artwork.
- Bundled candidate v18 uses the current main v17 catalog source (979 definitions, 3,137 art variants) converted without changing its artwork IDs or credits. The prior Table bundle was v13. No live catalog changed by this branch.

## Validation

- Full Table suite: 2,283 passed, 27 expected skips (before the subsequent shared 8-case regression file was added; no failures). Subsequent final analyzer: no issues. Focused shared/Table suite: 60 passed; additional corrupt-cache assertion rerun: 5 passed.
- Browser opt-in integration (`flutter test --platform chrome --dart-define=TABLET_NETWORK_IMAGE_TEST=true test/remote_artwork_web_regression_test.dart`): passed using real Soldier Scryfall image bytes. Old-form and new-form URLs shared the same validated bytes for full and crop, and actual image rendering was observed. The test waits for async browser decode instead of assuming one fixed-duration delay is enough.
- Native simulated offline test used actual JPEG and WebP bytes in isolated historical/current cache keys, including corrupt-modern/valid-old recovery. No actual user save or media store was used.
- Both migrated Squirrel Girl WebP URLs returned HTTP 200 with `image/webp`.

No Firebase distribution, physical iPad install, main merge or publication. The production rollout must release compatible clients before the migrated OTA catalog is published. The existing public v17 catalog remains untouched by this feature branch.
