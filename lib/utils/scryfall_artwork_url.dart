/// Format compatibility for Scryfall CDN artwork.
///
/// Legacy selections are kept unchanged on disk. Normalize at the network
/// boundary so old boards, decks, and preferences can continue to resolve, and
/// never rewrite local uploads or URLs from other hosts.
class ScryfallArtworkUrl {
  const ScryfallArtworkUrl._();

  static final _path = RegExp(
    r'^/([a-z_]+)/(front|back)/([0-9a-f])/([0-9a-f])/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\.(jpg|webp|png)$',
  );

  static (Uri, RegExpMatch)? _parse(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'cards.scryfall.io' ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443)) {
      return null;
    }
    final match = _path.firstMatch(uri.path);
    if (match == null || !match[5]!.startsWith('${match[3]}${match[4]}')) {
      return null;
    }
    return (uri, match);
  }

  static String _replace(
    Uri uri,
    RegExpMatch match,
    String variant,
    String ext,
  ) => uri
      .replace(
        path: '/$variant/${match[2]}/${match[3]}/${match[4]}/${match[5]}.$ext',
      )
      .toString();

  /// The supported replacement for an exact retiring image URL.
  /// Already-current URLs and unknown formats are returned verbatim.
  static String normalize(String url) {
    final parsed = _parse(url);
    if (parsed == null) return url;
    final (uri, match) = parsed;
    if (match[6] != 'jpg') return url;
    return switch (match[1]) {
      'small' => _replace(uri, match, 'thumb', 'webp'),
      'border_crop' => _replace(uri, match, 'crop', 'webp'),
      'large' => _replace(uri, match, 'display', 'webp'),
      'art_crop' => _replace(uri, match, 'art', 'webp'),
      _ => url,
    };
  }

  /// The image data for a legacy/new cache alias uses the same face and kind.
  /// Do not discard query strings: previous cache keys included them.
  static String? legacyAlias(String url) {
    final parsed = _parse(normalize(url));
    if (parsed == null) return null;
    final (uri, match) = parsed;
    if (match[6] != 'webp') return null;
    return switch (match[1]) {
      'thumb' => _replace(uri, match, 'small', 'jpg'),
      'crop' => _replace(uri, match, 'border_crop', 'jpg'),
      'display' => _replace(uri, match, 'large', 'jpg'),
      'art' => _replace(uri, match, 'art_crop', 'jpg'),
      _ => null,
    };
  }

  /// Derive the illustration-only variant without changing the selected URL.
  static String? artCrop(String url) {
    final parsed = _parse(normalize(url));
    if (parsed == null) return null;
    final (uri, match) = parsed;
    if (match[1] != 'display' || match[6] != 'webp') return null;
    return _replace(uri, match, 'art', 'webp');
  }

  /// Already-cropped art should not be cropped a second time by the client.
  static bool isArtCrop(String url) {
    final parsed = _parse(normalize(url));
    return parsed != null && parsed.$2[1] == 'art' && parsed.$2[6] == 'webp';
  }

  /// Equivalent selected display images across formats share a printing face;
  /// an illustration crop and a full-card image remain distinct selections.
  /// Scryfall's query string is a cache-buster, not the artwork identity.
  static bool equivalent(String? first, String? second) {
    if (first == second) return true;
    if (first == null || second == null) return false;
    final a = _parse(normalize(first));
    final b = _parse(normalize(second));
    if (a == null || b == null) return false;
    return a.$1.path == b.$1.path;
  }

  /// Safe comparison for artist and set lookup. Unlike a render-selection
  /// match, an illustration crop may share the same printing face.
  static bool samePrinting(Object? first, Object? second) =>
      first is String &&
      second is String &&
      printingIdentity(first) == printingIdentity(second);

  /// Artist metadata is shared across render variants, but never across faces.
  static String printingIdentity(String url) {
    final parsed = _parse(url);
    if (parsed == null) return url;
    final match = parsed.$2;
    return 'scryfall:${match[2]}:${match[5]}';
  }
}
