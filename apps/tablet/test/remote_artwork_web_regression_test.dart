import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/ui/table_artwork.dart';

// Explicit opt-in integration gate: uses the real catalog/CDN, not test imagery.
// flutter test --platform chrome --dart-define=TABLET_NETWORK_IMAGE_TEST=true ...
void main() {
  const canonical =
      'https://cards.scryfall.io/large/front/c/8/c8ae31d1-9a6e-43f3-9b04-bd15699f73d6.jpg';
  const legacyCrop =
      'https://cards.scryfall.io/art_crop/front/c/8/c8ae31d1-9a6e-43f3-9b04-bd15699f73d6.jpg';
  const currentCrop =
      'https://cards.scryfall.io/art/front/c/8/c8ae31d1-9a6e-43f3-9b04-bd15699f73d6.webp';
  const enabled = kIsWeb && bool.fromEnvironment('TABLET_NETWORK_IMAGE_TEST');
  late Uint8List decoded;

  setUpAll(() async {
    if (!enabled) return;
    // Browser integration requires actual async network/decode outside
    // widget fake-time; the old and current URL must reuse the same bytes.
    decoded = await TableArtwork.validatedBytes(legacyCrop);
    expect(
      identical(decoded, await TableArtwork.validatedBytes(currentCrop)),
      isTrue,
    );
  });

  testWidgets('actual Soldier art renders from the same validated web bytes', (
    tester,
  ) async {
    Widget view() => const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 300,
          height: 200,
          child: TableArtwork(url: canonical, crop: true, showLoadStatus: true),
        ),
      ),
    );
    await tester.pumpWidget(view());
    // FutureBuilder first mounts Image.memory, whose renderer decode is a
    // separate asynchronous step. Give both steps real wall time, then pump.
    for (var attempt = 0; attempt < 30; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump();
      final raw = find.byType(RawImage);
      if (raw.evaluate().length == 1 &&
          tester.widget<RawImage>(raw).image != null) {
        break;
      }
    }
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<MemoryImage>());
    expect(identical((image.image as MemoryImage).bytes, decoded), isTrue);
    expect(
      tester.widget<RawImage>(find.byType(RawImage)).image,
      isNotNull,
      reason: 'The Flutter renderer must decode and paint the WebP',
    );
    await tester.pumpWidget(view());
    await tester.pumpAndSettle();
    expect(
      identical(
        (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes,
        decoded,
      ),
      isTrue,
    );
    expect(find.byType(AnimatedOpacity), findsNothing);
    expect(tester.takeException(), isNull);
  }, skip: !enabled);
}
