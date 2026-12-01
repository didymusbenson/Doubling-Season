import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/features/preset_service.dart';
import 'package:tripling_table/services/remote_artwork_byte_cache.dart';
import 'package:tripling_table/ui/artwork_credit.dart';
import 'package:tripling_table/ui/table_artwork.dart';

import 'support/table_fixture.dart';

const _face = 'c/8/c8ae31d1-9a6e-43f3-9b04-bd15699f73d6';
const _legacy = 'https://cards.scryfall.io/large/front/$_face.jpg?42';
const _display = 'https://cards.scryfall.io/display/front/$_face.webp?42';
const _legacyCrop = 'https://cards.scryfall.io/art_crop/front/$_face.jpg?42';
const _crop = 'https://cards.scryfall.io/art/front/$_face.webp?42';
const _back = 'https://cards.scryfall.io/display/back/$_face.webp?42';
const _custom = 'https://example.test/large/front/$_face.jpg?42';

// Real 3x2 JPEG and WebP images, encoded from a tiny synthetic color field.
const _jpeg =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAMDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDiKKKK0PpT/9k=';
const _webp =
    'UklGRjIAAABXRUJQVlA4ICYAAABwAQCdASoDAAIAAUAmJaACdAGIQAD+9BRIJ/8s//2W/7LeEAAAAA==';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fresh and warm cache requests reuse modern keys and bytes', () async {
    final calls = <String>[];
    final bytes = Uint8List.fromList([1, 2, 3]);
    final cache = RemoteArtworkByteCache(
      loadBytes: (url) async {
        calls.add(url);
        return bytes;
      },
    );
    final first = cache.load(_legacy);
    expect(identical(first, cache.load(_display)), isTrue);
    expect(await first, bytes);
    expect(identical(cache.peek(_legacy), cache.peek(_display)), isTrue);
    await cache.load(_legacyCrop, fallback: _legacy);
    expect(cache.peek(_crop, fallback: _display), bytes);
    await cache.load(_back);
    await cache.load(_custom);
    expect(calls, [_display, _crop, _back, _custom]);
    cache.evict(_legacy);
    expect(cache.peek(_display), isNull);
  });

  test(
    'missing modern crop falls back to cached display without old network URL',
    () async {
      final calls = <String>[];
      final bytes = Uint8List.fromList([7]);
      final cache = RemoteArtworkByteCache(
        loadBytes: (url) async {
          calls.add(url);
          if (url == _crop) throw StateError('crop unavailable');
          return bytes;
        },
      );
      expect(await cache.load(_legacy), bytes);
      expect(await cache.load(_legacyCrop, fallback: _legacy), bytes);
      expect(calls, [_display, _crop]);
      expect(cache.peek(_crop, fallback: _display), bytes);
    },
  );

  testWidgets('native uses legacy JPEG and modern WebP disk caches offline', (
    tester,
  ) async {
    final storage = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('webp-table-art-'),
    ))!;
    addTearDown(() async => storage.delete(recursive: true));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(channel, (_) async => storage.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final cached = Directory('${storage.path}/artwork_cache');
    // No network: the old display JPEG exists only under its legacy URL key,
    // and new art-crop bytes exist only under the modern URL key.
    final jpeg = base64Decode(_jpeg);
    final webp = base64Decode(_webp);
    await tester.runAsync(() async {
      await cached.create();
      await File(
        '${cached.path}/${md5.convert(utf8.encode(_legacy))}.jpg',
      ).writeAsBytes(jpeg);
      await File(
        '${cached.path}/${md5.convert(utf8.encode(_crop))}.jpg',
      ).writeAsBytes(webp);
      final oldValidated = await TableArtwork.validatedBytes(_legacy);
      final newValidated = await TableArtwork.validatedBytes(_display);
      expect(oldValidated, jpeg);
      expect(identical(oldValidated, newValidated), isTrue);
      // A corrupt modern cache must not delete a valid historical JPEG when
      // validating a legacy selection. Use a separate stable cache-buster.
      final oldCorruptCase = '$_legacy&corrupt-case';
      final newCorruptCase = '$_display&corrupt-case';
      final oldFile = File(
        '${cached.path}/${md5.convert(utf8.encode(oldCorruptCase))}.jpg',
      );
      final newFile = File(
        '${cached.path}/${md5.convert(utf8.encode(newCorruptCase))}.jpg',
      );
      await oldFile.writeAsBytes(jpeg);
      await newFile.writeAsBytes([0, 1, 2]);
      await expectLater(
        TableArtwork.validatedBytes(oldCorruptCase),
        throwsA(anything),
      );
      expect(await oldFile.exists(), isTrue);
      expect(await newFile.exists(), isFalse);
      expect(await TableArtwork.validatedBytes(oldCorruptCase), jpeg);

      final cropValidated = await TableArtwork.validatedBytes(_legacyCrop);
      expect(cropValidated, webp);
      expect(
        identical(cropValidated, await TableArtwork.validatedBytes(_crop)),
        isTrue,
      );
    });
    await tester.pumpWidget(
      const MaterialApp(home: TableArtwork(url: _legacy, crop: true)),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as MemoryImage).bytes, webp);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  test(
    'legacy and current printing stacks merge and deduplicate without saved URL rewriting',
    () async {
      final f = TableFixture(
        stateWithTokens([
          sampleToken(id: 'old', artworkUrl: _legacy),
          sampleToken(id: 'new', artworkUrl: _display),
          sampleToken(id: 'back', artworkUrl: _back),
          sampleToken(id: 'custom', artworkUrl: _custom),
        ]),
      );
      await f.initialize();
      addTearDown(f.dispose);
      final initial = f.repository.encoded;
      expect(f.token('old').artworkUrl, _legacy);
      expect(f.repository.encoded, initial);
      final presets = PresetService(f.controller, f.catalog);
      final preset = await presets.save(f.playerId, 'Format compatibility');
      final saved = preset['tokens'] as List;
      expect(saved.map((t) => t['artworkUrl']), [_legacy, _back, _custom]);
      await f.board.mergeTokens(f.playerId, 'new', 'old');
      expect(f.token('old').amount, 6);
      expect(f.token('old').artworkUrl, _legacy);
      await expectLater(
        f.board.mergeTokens(f.playerId, 'back', 'old'),
        throwsStateError,
      );
      await expectLater(
        f.board.mergeTokens(f.playerId, 'custom', 'old'),
        throwsStateError,
      );
      await presets.load(f.playerId, preset['id'] as String);
      expect(f.player.tokens.map((t) => t.artworkUrl), [
        _legacy,
        _back,
        _custom,
      ]);
      expect(
        (await f.repository.open()).state.session
            .player(f.playerId)
            .tokens
            .map((t) => t.artworkUrl),
        [_legacy, _back, _custom],
      );
    },
  );

  test(
    'printing credit survives format/crop, but not different face or unrelated host',
    () {
      expect(sameArtworkPrinting(_legacy, _display), isTrue);
      expect(sameArtworkPrinting(_legacy, _crop), isTrue);
      expect(sameArtworkPrinting(_legacy, _back), isFalse);
      expect(sameArtworkPrinting(_legacy, _custom), isFalse);
      expect(sameArtworkPrinting(_custom, '$_custom&other=1'), isFalse);
    },
  );
}
