import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'monarch_crown.dart';

/// Fit the total symmetrically, then anchor the delta to its painted text bounds.
/// Delta presence/sign never shifts the total, and neither depends on corner
/// alignment. Reserved side slots also bound long signed changes.
class GestureTotal extends StatelessWidget {
  final String playerId;
  final String metric, changeLabel;
  final bool monarch;
  final int life;
  final int? delta;
  final Color? color;
  final double fontSize;
  const GestureTotal({
    super.key,
    required this.playerId,
    this.metric = 'life',
    this.changeLabel = 'Life change',
    required this.monarch,
    required this.life,
    required this.delta,
    required this.color,
    required this.fontSize,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = DefaultTextStyle.of(context).style.merge(
        TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w400,
          height: 1,
          color: color,
        ),
      );
      final scaler = MediaQuery.textScalerOf(context);
      final painter = TextPainter(
        text: TextSpan(text: '$life', style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final slot = math.min(
        box.maxWidth * .19,
        box.maxWidth < 180 ? 26.0 : 42.0,
      );
      const gap = 4.0;
      final available = math.max(1.0, box.maxWidth - 2 * (slot + gap + 2));
      final scale = math.min(
        1.0,
        math.min(available / painter.width, box.maxHeight / painter.height),
      );
      final width = painter.width * scale;
      final height = painter.height * scale;
      painter.dispose();
      final positive = (delta ?? 0) >= 0;
      final numberLeft = (box.maxWidth - width) / 2;
      final numberTop = (box.maxHeight - height) / 2;
      // Perch on the leading digit, rather than adding a separate status chip.
      // These are the same fitted text bounds used by the delta. The crown
      // therefore follows negative/long totals and text scaling without moving
      // the number, delta, ledger, or either full life hit region.
      final crownSize = math.min(56.0, height * .68);
      final crownLeft = math.max(3.0, numberLeft - crownSize * .36);
      final crownTop = numberTop - crownSize * .50;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: (box.maxWidth - width) / 2,
            top: (box.maxHeight - height) / 2,
            width: width,
            height: height,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$life',
                key: ValueKey('$playerId-$metric-number'),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                style: style,
              ),
            ),
          ),
          if (monarch)
            Positioned(
              left: crownLeft,
              top: crownTop,
              width: crownSize,
              height: crownSize,
              child: TweenAnimationBuilder<double>(
                key: ValueKey('$playerId-monarch-crown'),
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.scale(
                    scale: .88 + .12 * value,
                    alignment: Alignment.bottomRight,
                    child: child,
                  ),
                ),
                child: Transform.rotate(
                  angle: -.24,
                  child: MonarchCrown(size: crownSize, worn: true),
                ),
              ),
            ),
          Positioned(
            left: positive
                ? (box.maxWidth + width) / 2 + gap
                : (box.maxWidth - width) / 2 - gap - slot,
            top: 0,
            bottom: 0,
            width: slot,
            child: KeyedSubtree(
              key: ValueKey('$playerId-$metric-delta'),
              child: delta == null
                  ? const SizedBox.shrink()
                  : Align(
                      alignment: positive
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Semantics(
                          label: '$changeLabel ${positive ? '+' : ''}$delta',
                          liveRegion: true,
                          child: Text(
                            '${positive ? '+' : ''}$delta',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      );
    },
  );
}
