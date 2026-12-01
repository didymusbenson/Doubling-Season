# Scryfall WebP transition — release candidate (December 1, 2026)

Scryfall announced retirement of the legacy small, large, art-crop and
border-crop JPEG variants on January 1, 2027:
https://scryfall.com/blog/new-webp-images-jpeg-deprecations-237.
The replacement image URIs are live. The current normal/JPEG and PNG
variants are not part of this change.

## Scope and implementation

- Exact HTTPS Scryfall CDN paths are translated at the network boundary:
  small → thumb, large → display, art_crop → art, border_crop → crop
  (JPEG → WebP). The printing UUID, front/back face and query are retained;
  nonmatching URLs, local file uploads, tablet media and data URIs remain
  unchanged.
- The shared ArtworkManager checks original and equivalent-format URL
  hashes in the native cache, including inverse aliases for old expanded
  artwork. It writes newly downloaded content under the canonical request
  hash, retaining the historical cache filename convention so old files
  are still readable. Flutter decodes by the file contents. The cache
  keeps queries and render variants distinct; no cached user uploads are
  deleted or rewritten.
- Phone web image loads, native downloads, expanded crop derivation,
  already-cropped art, and the tablet web/native byte cache on main all use
  the same URL policy. The newer tablet feedback branch is addressed
  separately, not replaced by this older main implementation.
- Rendering selection/clean stack comparisons recognize equivalent
  JPEG/WebP formats, while distinct faces and cropped/full variants remain
  separate. Set and artist lookup share printing-face identity across
  formats. Saved boards, presets, utility options and last-used preferences
  are not rewritten. The historical old Rhys default JPEG constant remains
  only as the exact-match migration sentinel, not a newly requested URL.
- Both token generation pipelines, 30 static Season utility artwork URLs,
  and 26 artwork URLs across 24 custom token definitions move to the supported format.
  There were no retired URL literals in production code left except the
  historical sentinel. Main's older tablet utility defaults were converted
  separately as well.
- The next catalog candidate (v18) is a URL-only transformation of live
  v17 at 302cd2e6cec9f24340ab7e443a7a1caef15169d8: all 979 definitions,
  3,137 art entries, artists, sets and rules metadata remain identical.
  SHA256 e9158d243a8816f498980e8c3dbb3fd8628c711aa8151a92a39835cd981f451f,
  916,163 bytes; manifest digest and length independently checked. The
  existing minimum app version is unchanged in this candidate; do not
  invent a release-version floor before the compatible release exists.

## Validation

- Dart/Flutter analyzer clean for the root app and for main's tablet app.
- Local release web builds of the root app and main's tablet app succeeded
  with Flutter 3.41.2 (including both Wasm dry runs).
- The eight shared native Flutter regression tests pass. They cover exact
  URL/face/query mapping, unrelated URLs and uploads, expanded crop
  derivation, credited old selections, clean stack compatibility, cold
  mocked requests against retired endpoints, valid synthetic WebP decoding
  under the historic .jpg cache filename, warm offline full and derived
  legacy caches, and failed derived-request fallback.
- Main's full tablet native suite: 1,052 passed and 7 skipped. An additional
  two focused tablet regressions pass: Scute merges equivalent formats but
  not another face; choosing the equivalent format retains saved option
  identity and undo restores the exact previous state.
- Real Chrome integration: legacy Soldier art-crop selection loads actual
  WebP bytes from the new CDN; the equivalent current endpoint shares the
  same validated byte object; the Flutter RawImage resolves and paints it
  and re-rendering retains the same bytes. The integration test primes the
  network outside fake time and waits for the actual renderer frame.
- Real Scryfall API response for one representative printing exposed all
  supported current variants. On the Soldier fixture, both new display/art
  and original large/art-crop returned HTTP 200 and expected MIME types;
  new art endpoint provided Access-Control-Allow-Origin: *.
- Python checks independently confirmed all data changes are URL-only;
  generated URL construction, strict legacy conversion, preservation of
  third-party URLs and current normal JPEG, plus manifest integrity.

No physical iOS/Android device was installed or touched. Native mobile
manual visual/upgrade acceptance and store release work remain separate.

## Rollout restriction

This feature branch is deliberately not merged or deployed. Main's raw
GitHub token data is itself the live OTA channel, so merging the entire
feature branch would publish v18 immediately. Build/release compatible
clients first; publish the regenerated catalog once ready. Keep runtime
commits distinct from catalog commit 6980da57f16959d4e90261354856b2b4b78fb14a
if this ordering requires a runtime-only release branch. Existing older
clients may still show warm JPEG caches, but cannot be guaranteed to reopen
uncached legacy saved references after retirement; data-only OTA is not a
replacement for the compatible client upgrade. No mass user-data migration,
signing, installation, default-branch merge or Pages deployment performed.
