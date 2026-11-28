import 'package:flutter/material.dart';

/// A text-sized reading surface rather than a heavier tint over the entire
/// illustration. A single plate also keeps multiline rules visually grouped.
class UtilityArtCaption extends StatelessWidget {
  const UtilityArtCaption({
    super.key,
    required this.onArtwork,
    required this.child,
  });

  final bool onArtwork;
  final Widget child;

  @override
  Widget build(BuildContext context) => !onArtwork
      ? child
      : DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xC0141917),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child: child,
            ),
          ),
        );
}
