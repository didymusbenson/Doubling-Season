import 'package:flutter/material.dart';

import '../domain/table_state.dart';
import '../domain/input_validation.dart';
import '../features/board_service.dart';

/// Gameplay belongs on the board. Management remains a separate destination.
class UtilityInlineActions extends StatefulWidget {
  final BoardService board;
  final String playerId;
  final UtilityState utility;
  final VoidCallback? onOpenDetails;
  final List<Widget> management;
  final Widget? valueControl;
  const UtilityInlineActions({
    super.key,
    required this.board,
    required this.playerId,
    required this.utility,
    this.onOpenDetails,
    this.management = const [],
    this.valueControl,
  });

  static const labels = {
    'rhys_the_redeemed': 'Copy Tokens',
    'krenko_mob_boss': 'Make Goblins',
    'krenko_tin_street': 'Make Goblins',
    'hare_apparent': 'Make Rabbits',
    'the_unbeatable_squirrel_girl': 'Make Squirrels',
    'academy_manufactor': 'Make Tokens',
    'cathars_crusade': 'Resolve All',
    'brudiclad_telchor_engineer': 'Resolve Trigger',
  };

  @override
  State<UtilityInlineActions> createState() => _UtilityInlineActionsState();
}

class _UtilityInlineActionsState extends State<UtilityInlineActions> {
  bool _working = false;
  String? _message;
  Future<void> _resolve({bool quick = false}) async {
    if (_working) return;
    final kind = widget.utility.kind;
    final scope = widget.board.scope(widget.playerId);
    setState(() {
      _working = true;
      _message = null;
    });
    try {
      // An immediately preceding step is already queued but may not yet
      // appear in durable state. Enqueue this action behind it, not behind
      // any later gestures, and let the service use the live count at its turn.
      final canPreflight = !widget.board.controller.busy;
      if (canPreflight &&
          kind != 'cathars_crusade' &&
          widget.board
              .utilityPreview(widget.playerId, widget.utility.id)
              .isEmpty) {
        if (mounted) setState(() => _message = 'No tokens to create.');
        return;
      }
      if (canPreflight &&
          kind == 'cathars_crusade' &&
          !quick &&
          widget.utility.value <= 0) {
        if (mounted) setState(() => _message = 'No pending triggers.');
        return;
      }
      await widget.board.utilityAction(
        widget.playerId,
        widget.utility.id,
        quick: quick,
        captured: scope,
      );
    } catch (error) {
      if (mounted) setState(() => _message = inputErrorMessage(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.utility.kind;
    final label =
        UtilityInlineActions.labels.containsKey(kind) &&
            widget.utility.legacySingleStepHold
        ? widget.utility.configuration['actionButtonText'] as String? ??
              UtilityInlineActions.labels[kind]
        : UtilityInlineActions.labels[kind];
    if (label == null) {
      if (widget.management.isEmpty) return const SizedBox.shrink();
      return Wrap(spacing: 4, children: widget.management);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Keep the primary action beside its value rather than sizing the
            // header from its name. Only wrap the pair when a narrow lane or
            // large text would otherwise leave an unreadable action label.
            final value = widget.valueControl;
            final inlineValue =
                value != null &&
                (value is! SizedBox || value.width != double.infinity) &&
                constraints.maxWidth >=
                    96 + MediaQuery.textScalerOf(context).scale(100);
            final primary = FilledButton.tonal(
              key: ValueKey('utility-action-${widget.utility.id}'),
              style: value == null
                  ? null
                  : FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
              onPressed: _working
                  ? null
                  : kind == 'brudiclad_telchor_engineer'
                  ? widget.onOpenDetails
                  : () => _resolve(),
              child: Text(_working ? 'Working…' : label),
            );
            return Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (inlineValue)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      value,
                    ],
                  )
                else if (value != null) ...[
                  primary,
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: value,
                  ),
                ] else
                  primary,
                if (kind == 'cathars_crusade')
                  OutlinedButton(
                    key: ValueKey('utility-quick-${widget.utility.id}'),
                    onPressed: _working ? null : () => _resolve(quick: true),
                    child: const Text('Quick +1/+1'),
                  ),
                ...widget.management,
              ],
            );
          },
        ),
        if (_message != null)
          Text(
            _message!,
            key: ValueKey('utility-feedback-${widget.utility.id}'),
          ),
      ],
    );
  }
}
