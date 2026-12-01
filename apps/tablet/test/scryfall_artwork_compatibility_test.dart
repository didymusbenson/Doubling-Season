import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:doubling_season/models/item.dart';
import 'package:doubling_season/models/token_definition.dart';
import 'package:doubling_season/services/token_merge_compatibility.dart';
import 'package:doubling_season/utils/artwork_credit_resolver.dart';
import 'package:doubling_season/utils/artwork_manager.dart';
import 'package:doubling_season/utils/artwork_metadata_enricher.dart';
import 'package:doubling_season/utils/scryfall_artwork_url.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// Test the public path-provider plugin without modifying production injection.
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

const _id = '71dc8556-a658-40e1-8a93-6a62af208a28';
String _url(String kind, String extension, {String face = 'front'}) =>
    'https://cards.scryfall.io/$kind/$face/7/1/$_id.$extension?123%20v';

class _TestPaths extends PathProviderPlatform {
  final String supportPath;
  _TestPaths(this.supportPath);

  @override
  Future<String?> getApplicationSupportPath() async => supportPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final legacy = _url('large', 'jpg');
  final display = _url('display', 'webp');
  final legacyArt = _url('art_crop', 'jpg');
  final art = _url('art', 'webp');

  test('retired variants normalize exactly and preserve face and query', () {
    for (final pair in [
      ('large', 'display'),
      ('art_crop', 'art'),
      ('small', 'thumb'),
      ('border_crop', 'crop'),
    ]) {
      for (final face in ['front', 'back']) {
        final old = _url(pair.$1, 'jpg', face: face);
        final next = _url(pair.$2, 'webp', face: face);
        expect(ScryfallArtworkUrl.normalize(old), next);
        expect(ScryfallArtworkUrl.normalize(next), next);
        expect(ScryfallArtworkUrl.legacyAlias(next), old);
        expect(ScryfallArtworkUrl.equivalent(old, next), isTrue);
      }
    }
  });

  test('nonretired and unrelated sources remain verbatim', () {
    for (final url in [
      'file:///my/custom.jpg',
      'tablet-art:abc',
      'data:image/png;base64,test',
      legacy.replaceFirst('cards.scryfall.io', 'example.com'),
      legacy.replaceFirst('https:', 'http:'),
      legacy.replaceFirst('cards.scryfall.io', 'cards.scryfall.io.evil.test'),
      legacy.replaceFirst('cards.scryfall.io', 'u@cards.scryfall.io'),
      legacy.replaceFirst('cards.scryfall.io', 'cards.scryfall.io:8000'),
      legacy.replaceFirst('/7/1/', '/f/f/'),
      _url('normal', 'jpg'),
      _url('png', 'png'),
    ]) {
      expect(ScryfallArtworkUrl.normalize(url), url);
      expect(ScryfallArtworkUrl.artCrop(url), isNull);
    }
  });

  test('expanded rendering and already cropped selections', () {
    for (final input in [legacy, display]) {
      expect(ArtworkManager.deriveScryfallArtCropUrl(input), art);
      final expanded = ArtworkManager.expandedRenderSource(input);
      expect(expanded.url, art);
      expect(expanded.useCanonicalCrop, isFalse);
      final full = ArtworkManager.expandedRenderSource(
        input,
        renderer: ExpandedArtworkRenderer.canonical,
      );
      expect(full.url, display);
      expect(full.useCanonicalCrop, isTrue);
    }
    for (final input in [legacyArt, art]) {
      expect(ArtworkManager.expandedRenderSource(input).url, art);
      expect(
        ArtworkManager.expandedRenderSource(input).useCanonicalCrop,
        isFalse,
      );
      expect(ArtworkManager.getCropPercentages(input).values, everyElement(0));
    }
  });

  test(
    'saved selection and credits survive updated catalog, excluding other faces',
    () {
      final authoritative = [
        ArtworkVariant(set: 'HOU', url: display, artist: 'Original artist'),
        ArtworkVariant(
          set: 'HOU',
          url: _url('display', 'webp', face: 'back'),
          artist: 'Back artist',
        ),
      ];
      final updated = ArtworkMetadataEnricher.merge(
        existing: [ArtworkVariant(set: 'HOU', url: legacy)],
        authoritative: authoritative,
        selectedUrl: legacy,
      );
      expect(updated, hasLength(2));
      expect(updated.first.url, legacy);
      expect(updated.first.artist, 'Original artist');
      expect(updated.last.artist, 'Back artist');
      expect(
        ArtworkCreditResolver.forSelection(
          url: legacy,
          variants: authoritative,
        ),
        'Original artist',
      );
      expect(
        ArtworkCreditResolver.forSelection(url: art, variants: authoritative),
        'Original artist',
      );
      expect(
        ArtworkCreditResolver.forSelection(
          url: _url('art_crop', 'jpg', face: 'back'),
          variants: [authoritative.first],
        ),
        ArtworkCreditResolver.unknownArtist,
      );
    },
  );

  test('only equivalent format selects the same clean token stack', () {
    final token = Item(name: 'Cat', pt: '1/1', artworkUrl: legacy);
    bool canMerge(String? url) => TokenMergeCompatibility.canMerge(
      token,
      name: 'Cat',
      pt: '1/1',
      colors: '',
      type: '',
      abilities: '',
      artworkUrl: url,
    );
    expect(canMerge(display), isTrue);
    expect(canMerge(display.replaceFirst('?123%20v', '?456')), isTrue);
    expect(canMerge(art), isFalse);
    expect(canMerge(_url('display', 'webp', face: 'back')), isFalse);
    expect(canMerge('file:///my/custom.jpg'), isFalse);
    expect(token.artworkUrl, legacy);
  });

  group('native cache and request boundary', () {
    late Directory temp;
    late PathProviderPlatform originalPlatform;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('scryfall-compat-test');
      originalPlatform = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TestPaths(temp.path);
    });

    tearDown(() async {
      PathProviderPlatform.instance = originalPlatform;
      await temp.delete(recursive: true);
    });

    Future<File> seedCache(String url, List<int> bytes) async {
      final dir = await ArtworkManager.getArtworkCacheDirectory();
      final hash = md5.convert(utf8.encode(url));
      return File('${dir.path}/$hash.jpg').writeAsBytes(bytes);
    }

    test('offline use reopens old full and derived-art cache keys', () async {
      final full = await seedCache(legacy, [1, 2]);
      final cropped = await seedCache(legacyArt, [3, 4]);
      await http.runWithClient(
        () async {
          expect(
            (await ArtworkManager.getCachedArtworkFile(display))?.path,
            full.path,
          );
          expect(
            (await ArtworkManager.getCachedArtworkFile(art))?.path,
            cropped.path,
          );
          expect(
            (await ArtworkManager.downloadArtwork(display))?.path,
            full.path,
          );
          final expanded = await ArtworkManager.resolveExpandedRenderSource(
            legacy,
          );
          expect(expanded.url, art);
          expect(expanded.useCanonicalCrop, isFalse);
          expect(await full.readAsBytes(), [1, 2]);
          expect(await cropped.readAsBytes(), [3, 4]);
        },
        () =>
            MockClient((_) async => throw StateError('Must not fetch offline')),
      );
    });

    test(
      'cold cache requests only current endpoints; both formats reopen',
      () async {
        final requested = <String>[];
        // Synthetic 2x3 lossless WebP; non-user test data.
        final bytes = base64Decode(
          'UklGRh4AAABXRUJQVlA4TBEAAAAvAYAAAAdQlGZUpv+BiOh/AAA=',
        );
        await http.runWithClient(
          () async {
            final file = await ArtworkManager.downloadArtwork(legacy);
            expect(file, isNotNull);
            expect(await file!.readAsBytes(), bytes);
            final codec = await ui.instantiateImageCodec(
              await file.readAsBytes(),
            );
            final frame = await codec.getNextFrame();
            expect(frame.image.width, 2);
            expect(frame.image.height, 3);
            frame.image.dispose();
            codec.dispose();
            expect(
              (await ArtworkManager.getCachedArtworkFile(display))?.path,
              file.path,
            );
            expect(
              (await ArtworkManager.getCachedArtworkFile(legacy))?.path,
              file.path,
            );
            final expanded = await ArtworkManager.resolveExpandedRenderSource(
              legacy,
            );
            expect(expanded.url, art);
            expect(expanded.useCanonicalCrop, isFalse);
            expect(await ArtworkManager.isArtworkCached(legacyArt), isTrue);
          },
          () => MockClient((request) async {
            requested.add(request.url.toString());
            if (request.url.path.endsWith('.jpg')) {
              return http.Response('Retired', 410);
            }
            return http.Response.bytes(
              bytes,
              200,
              headers: {'content-type': 'image/webp'},
            );
          }),
        );
        expect(requested, [display, art]);
      },
    );

    test(
      'failed derived request falls back to saved legacy full cache',
      () async {
        final original = await seedCache(legacy, [1, 2]);
        await http.runWithClient(
          () async {
            final fallback = await ArtworkManager.resolveExpandedRenderSource(
              legacy,
            );
            expect(fallback.url, display);
            expect(fallback.useCanonicalCrop, isTrue);
            expect(
              (await ArtworkManager.getCachedArtworkFile(fallback.url))?.path,
              original.path,
            );
          },
          () => MockClient((request) async {
            expect(request.url.toString(), art);
            return http.Response('Unavailable', 410);
          }),
        );
        expect(await original.readAsBytes(), [1, 2]);
      },
    );
  });
}
