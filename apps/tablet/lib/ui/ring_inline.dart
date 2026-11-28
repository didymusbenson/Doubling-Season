import 'package:flutter/material.dart';
import '../domain/table_state.dart';
import '../features/ring_service.dart';
import 'utility_art_caption.dart';

/// Ring progress is independent of an optional bearer label in its details.
class RingInline extends StatelessWidget {
  final UtilityState utility;
  final VoidCallback onTempt;
  final Widget? trailing;
  const RingInline({
    super.key,
    required this.utility,
    required this.onTempt,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      UtilityArtCaption(
        onArtwork: utility.displayedArtworkUrl != null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (RingService.stage(utility) == 0)
              Text(
                'Next temptation: ${RingService.reminders.first}',
                key: ValueKey('ring-next-ability-${utility.id}'),
                style: const TextStyle(fontSize: 12),
              )
            else
              for (var i = 0; i < RingService.stage(utility); i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${i + 1}. ${RingService.reminders[i]}',
                    key: ValueKey('ring-active-ability-${utility.id}-$i'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            if (RingService.bearer(utility).isNotEmpty)
              Text(
                'Bearer: ${RingService.bearer(utility)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
          ],
        ),
      ),
      LayoutBuilder(
        builder: (context, bounds) {
          final button = FilledButton.tonal(
            key: ValueKey('ring-tempt-${utility.id}'),
            style: trailing == null
                ? null
                : FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
            onPressed: onTempt,
            child: const Text('Tempt'),
          );
          if (trailing == null) return button;
          if (bounds.maxWidth <
                  96 + MediaQuery.textScalerOf(context).scale(100) ||
              trailing is SizedBox &&
                  (trailing as SizedBox).width == double.infinity) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                button,
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: trailing,
                ),
              ],
            );
          }
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [button, trailing!],
          );
        },
      ),
    ],
  );
}
