import '../models/token_definition.dart';
import 'scryfall_artwork_url.dart';

class ArtworkCreditResolver {
  const ArtworkCreditResolver._();

  static const String unknownArtist = 'Artist unknown';
  static const String userUploadedArtist = 'user uploaded';

  static String forVariant(ArtworkVariant variant) {
    if (variant.url.startsWith('file://')) return userUploadedArtist;
    final artist = variant.artist.trim();
    return artist.isEmpty ? unknownArtist : artist;
  }

  static String forSelection({
    required String url,
    required List<ArtworkVariant> variants,
  }) {
    if (url.startsWith('file://')) return userUploadedArtist;
    // Prefer the selected URL, then a format-equivalent printing face, so a
    // catalog refresh cannot erase the attribution on a saved JPEG selection.
    for (final variant in variants) {
      if (variant.url == url && variant.artist.trim().isNotEmpty) {
        return forVariant(variant);
      }
    }
    final identity = ScryfallArtworkUrl.printingIdentity(url);
    for (final variant in variants) {
      if (ScryfallArtworkUrl.printingIdentity(variant.url) == identity &&
          variant.artist.trim().isNotEmpty) {
        return forVariant(variant);
      }
    }
    return unknownArtist;
  }
}
