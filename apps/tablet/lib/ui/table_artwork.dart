import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:ui' as ui;
import 'package:doubling_season/utils/artwork_manager.dart';
import 'package:doubling_season/utils/scryfall_artwork_url.dart';
import '../services/tablet_media_store.dart';
import '../services/remote_artwork_byte_cache.dart';

class TableArtwork extends StatelessWidget {
  static final _webCache = RemoteArtworkByteCache(loadBytes: _fetchWebBytes);
  static final _nativeCache = RemoteArtworkByteCache(
    loadBytes: _fetchNativeBytes,
    // A cropped request keeps its policy entry and underlying source entry.
    capacity: 128,
  );
  static final Map<String, Uint8List> _inlineBytes = {};

  static RemoteArtworkByteCache get _remoteCache =>
      kIsWeb ? _webCache : _nativeCache;

  static Uint8List _inline(String source) {
    final existing = _inlineBytes[source];
    if (existing != null) return existing;
    final bytes = Uri.parse(source).data!.contentAsBytes();
    if (_inlineBytes.length >= 48) _inlineBytes.remove(_inlineBytes.keys.first);
    _inlineBytes[source] = bytes;
    return bytes;
  }

  static Future<Uint8List> _fetchNativeBytes(String source) async {
    final file =
        await ArtworkManager.getCachedArtworkFile(source) ??
        await ArtworkManager.downloadArtwork(source);
    final bytes = await file?.readAsBytes();
    if (bytes == null) {
      throw const FormatException('Artwork could not be downloaded.');
    }
    return bytes;
  }

  static Future<Uint8List> _fetchWebBytes(String source) async {
    final response = await http
        .get(Uri.parse(ScryfallArtworkUrl.normalize(source)))
        .timeout(const Duration(seconds: 20));
    final bytes = response.bodyBytes;
    if (response.statusCode != 200 ||
        bytes.isEmpty ||
        bytes.length > 12 * 1024 * 1024) {
      throw const FormatException('Artwork could not be downloaded.');
    }
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } finally {
      codec.dispose();
    }
    return bytes;
  }

  /// Validate a new choice before replacing the currently saved artwork.
  static Future<Uint8List> validatedBytes(String source) async {
    Uint8List? bytes;
    if (source.startsWith('tablet-art:')) {
      bytes = await TabletMediaStore.read(source);
    } else if (source.startsWith('data:image/')) {
      bytes = _inline(source);
    } else {
      final uri = Uri.tryParse(source);
      if (uri == null ||
          !{'http', 'https'}.contains(uri.scheme) ||
          uri.host.isEmpty) {
        throw const FormatException('Choose a complete image URL.');
      }
      bytes = await _remoteCache.load(
        source,
        retry: _remoteCache.failed(source),
      );
    }
    if (bytes == null || bytes.isEmpty || bytes.length > 12 * 1024 * 1024) {
      throw const FormatException(
        'The image could not be loaded. Choose an image smaller than 12 MB.',
      );
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
    } catch (_) {
      // Only a re-downloadable, corrupt cache is discarded; saved selection and
      // immutable user media survive every failed load.
      _remoteCache.evict(source);
      if (!kIsWeb &&
          (source.startsWith('https://') || source.startsWith('http://'))) {
        // The byte cache fetched the normalized URL; remove that exact
        // corrupt candidate before looking up the legacy disk alias.
        await ArtworkManager.deleteCachedArtwork(
          ScryfallArtworkUrl.normalize(source),
        );
      }
      rethrow;
    }
    return bytes;
  }

  final String? url;
  final BoxFit fit;
  final Widget? placeholder;
  final bool crop;
  final bool showLoadStatus;
  const TableArtwork({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.crop = false,
    this.showLoadStatus = false,
  });
  @override
  Widget build(BuildContext context) {
    Widget fallback() => placeholder ?? const SizedBox.expand();
    Widget memory(Uint8List bytes) => Image.memory(
      bytes,
      key: ObjectKey(bytes),
      fit: fit,
      gaplessPlayback: true,
      // Stable bytes reuse Flutter's decoded image across a drag proxy and
      // the dropped row. Reordering must not restart an artwork fade.
      errorBuilder: (_, _, _) => fallback(),
    );
    final source = url;
    if (source == null || source.isEmpty) return fallback();
    if (source.startsWith('tablet-art:')) {
      return FutureBuilder<Uint8List?>(
        key: ValueKey('media-art:$source'),
        initialData: TabletMediaStore.peek(source),
        future: TabletMediaStore.read(source),
        builder: (context, snapshot) =>
            snapshot.data == null ? fallback() : memory(snapshot.data!),
      );
    }
    try {
      if (source.startsWith('data:image/')) {
        return memory(_inline(source));
      }
      if (source.startsWith('http://') || source.startsWith('https://')) {
        final canonical = ScryfallArtworkUrl.normalize(source);
        final display = crop
            ? (ArtworkManager.deriveScryfallArtCropUrl(canonical) ?? canonical)
            : canonical;
        return StatefulBuilder(
          builder: (context, setState) {
            Widget status(bool failed) {
              if (!showLoadStatus || !kIsWeb) return fallback();
              if (!failed) {
                return const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              return Center(
                child: MergeSemantics(
                  child: Semantics(
                    label: 'Artwork unavailable. Retry loading image',
                    child: IconButton(
                      icon: const Icon(Icons.broken_image_outlined),
                      onPressed: () => setState(() {
                        for (final url in {display, canonical}) {
                          _remoteCache.evict(url);
                        }
                        _remoteCache.evict(display, fallback: canonical);
                      }),
                    ),
                  ),
                ),
              );
            }

            Widget loaded(Uint8List bytes) => Image.memory(
              bytes,
              fit: fit,
              gaplessPlayback: true,
              // Decoded bytes stay stable across rebuilds; don't restart a fade
              // or depend on a separate browser image-element request/frame.
              errorBuilder: (_, _, _) => status(true),
            );
            return FutureBuilder<Uint8List>(
              key: ValueKey('remote-art:$display|$canonical'),
              initialData: _remoteCache.peek(
                display,
                fallback: display == canonical ? null : canonical,
              ),
              future: _remoteCache.load(
                display,
                fallback: display == canonical ? null : canonical,
              ),
              builder: (context, snapshot) {
                if (snapshot.hasData) return loaded(snapshot.data!);
                return status(snapshot.hasError);
              },
            );
          },
        );
      }
    } catch (_) {
      /* Missing imported media never clears the selection. */
    }
    return fallback();
  }
}

/// The same joined, readable surface is shared by tokens and utilities.
class TableArtworkSurface extends StatelessWidget {
  static const defaultShade = Color(0x99000000);
  final Color artworkShade;
  final String? url;
  final Widget child;
  final String style;
  final bool expanded;
  final bool shadeArtwork;
  final BoxFit artworkFit;
  const TableArtworkSurface({
    super.key,
    required this.url,
    required this.child,
    this.style = 'full',
    this.expanded = false,
    this.shadeArtwork = true,
    this.artworkShade = defaultShade,
    // Preserve the art's aspect ratio while filling tall as well as wide
    // cards. Fit-width alone leaves bands above and below landscape art.
    this.artworkFit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (url != null)
        Positioned.fill(
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: SizedBox.expand(
                key: ValueKey('$url:$style'),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (style == 'fadeout' && !expanded)
                      Align(
                        alignment: Alignment.centerRight,
                        child: FractionallySizedBox(
                          widthFactor: .5,
                          heightFactor: 1,
                          child: ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [Colors.transparent, Colors.white],
                              stops: [0, .5],
                            ).createShader(bounds),
                            blendMode: BlendMode.dstIn,
                            child: TableArtwork(url: url, crop: true),
                          ),
                        ),
                      )
                    else
                      TableArtwork(url: url, crop: true, fit: artworkFit),
                    if (shadeArtwork) ColoredBox(color: artworkShade),
                  ],
                ),
              ),
            ),
          ),
        ),
      child,
    ],
  );
}
