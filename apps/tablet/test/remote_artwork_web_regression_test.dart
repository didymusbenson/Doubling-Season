import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/ui/table_artwork.dart';

// Explicit opt-in integration gate: uses the real catalog/CDN, not test imagery.
// flutter test --platform chrome --dart-define=TABLET_NETWORK_IMAGE_TEST=true ...
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const enabled = kIsWeb && bool.fromEnvironment('TABLET_NETWORK_IMAGE_TEST');
  const canonical =
      'https://cards.scryfall.io/large/front/c/8/c8ae31d1-9a6e-43f3-9b04-bd15699f73d6.jpg';
  const modernDisplay =
      'https://cards.scryfall.io/display/front/c/8/c8ae31d1-9a6e-43f3-9b04-bd15699f73d6.webp';
  const crop =
      'https://cards.scryfall.io/art_crop/front/c/8/c8ae31d1-9a6e-43f3-9b04-bd15699f73d6.jpg';
  const modernCrop =
      'https://cards.scryfall.io/art/front/c/8/c8ae31d1-9a6e-43f3-9b04-bd15699f73d6.webp';
  Uint8List? cropBytes;
  if (enabled) {
    // Live networking and image decode aren't fake-time widget operations.
    setUpAll(() async {
      final displayBytes = await TableArtwork.validatedBytes(canonical);
      expect(
        identical(
          displayBytes,
          await TableArtwork.validatedBytes(modernDisplay),
        ),
        isTrue,
      );
      cropBytes = await TableArtwork.validatedBytes(crop);
      expect(
        identical(cropBytes, await TableArtwork.validatedBytes(modernCrop)),
        isTrue,
      );
    });
  }
  testWidgets('actual Soldier art renders from the same validated web bytes', (
    tester,
  ) async {
    final decoded = cropBytes!;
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
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<MemoryImage>());
    expect(identical((image.image as MemoryImage).bytes, decoded), isTrue);
    // Decode completion happens outside fake test time on CanvasKit. Pump
    // until the decoded image reaches the render object, with a bounded wait.
    for (
      var i = 0;
      i < 60 && tester.widget<RawImage>(find.byType(RawImage)).image == null;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(
      tester.widget<RawImage>(find.byType(RawImage)).image,
      isNotNull,
      reason: 'Validated WebP bytes must reach the painted image.',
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
