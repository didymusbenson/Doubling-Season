import 'package:doubling_season/utils/scryfall_artwork_url.dart';
import 'package:doubling_season/widgets/artwork_credit_caption.dart';
import 'package:flutter/material.dart';

/// A known Scryfall printing keeps its credit across crop/display formats,
/// but opposite faces and unrelated image URLs must not borrow that credit.
bool sameArtworkPrinting(String? first, String? second) =>
    first != null &&
    second != null &&
    ScryfallArtworkUrl.printingIdentity(first) ==
        ScryfallArtworkUrl.printingIdentity(second);

String tabletArtworkArtist(String? url, String? artist) {
  if (url?.startsWith('tablet-art:') == true ||
      url?.startsWith('file://') == true) {
    return 'user uploaded';
  }
  final credit = artist?.trim() ?? '';
  return credit.isEmpty || credit == 'Custom URL' ? 'Artist unknown' : credit;
}

/// Keep the original application's nib, typography and single accessible credit.
class TabletArtworkCredit extends StatelessWidget {
  const TabletArtworkCredit({super.key, this.url, this.artist});
  final String? url, artist;
  @override
  Widget build(BuildContext context) => ArtworkCreditCaption(
    artist: tabletArtworkArtist(url, artist),
    alignment: WrapAlignment.center,
  );
}
