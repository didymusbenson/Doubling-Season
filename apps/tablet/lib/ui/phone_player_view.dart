part of 'table_screen.dart';

/// Focused seat, one utilities-then-tokens scroll body, approved action pod C.
/// Gameplay commands are the existing Table commands; this is presentation only.
class _PhonePlayerView extends StatefulWidget {
  const _PhonePlayerView({
    required this.controller,
    required this.board,
    required this.playerId,
    required this.onChooseSeat,
    required this.catalog,
    required this.lifeFeedback,
    required this.reorderFeedback,
    required this.interactionEpoch,
    required this.active,
    required this.inputLocked,
    required this.onInputLock,
    required this.onCancelGestures,
    required this.onOpen,
  });
  final TableController controller;
  final BoardService board;
  final String playerId;
  final VoidCallback onChooseSeat;
  final TabletCatalog catalog;
  final LifeTapFeedback lifeFeedback;
  final BoardReorderFeedback reorderFeedback;
  final int interactionEpoch;
  final bool active, inputLocked;
  final ValueChanged<bool> onInputLock;
  final VoidCallback onCancelGestures;
  final void Function(WorkspacePage, [String?]) onOpen;
  @override
  State<_PhonePlayerView> createState() => _PhonePlayerViewState();
}

class _PhonePlayerViewState extends State<_PhonePlayerView> {
  final scroll = ScrollController();
  late LifeTapFeedback feedback;
  String? expanded, error;
  bool moreOpen = false;
  String? sessionId;
  PlayerState get player => widget.controller.player(widget.playerId);
  bool get _hideLife =>
      widget.controller.state.settings[phoneHideLifePreference] == true;
  String _identity(PlayerState target) {
    final name = widget.controller.profile(target.seatId).name;
    return '$name · Seat ${widget.controller.session.seatNumber(target)}';
  }

  @override
  void initState() {
    super.initState();
    _bind();
    widget.reorderFeedback.addListener(_refresh);
  }

  void _bind() {
    sessionId = widget.controller.session.id;
    feedback = widget.lifeFeedback..addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _PhonePlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reorderFeedback != widget.reorderFeedback) {
      oldWidget.reorderFeedback.removeListener(_refresh);
      widget.reorderFeedback.addListener(_refresh);
    }
    if (oldWidget.playerId != widget.playerId) {
      expanded = null;
      moreOpen = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) scroll.jumpTo(0);
      });
    }
    if (sessionId != widget.controller.session.id ||
        oldWidget.lifeFeedback != widget.lifeFeedback) {
      feedback.removeListener(_refresh);
      _bind();
      expanded = null;
      error = null;
    }
    if (oldWidget.active != widget.active) moreOpen = false;
  }

  @override
  void dispose() {
    feedback.removeListener(_refresh);
    widget.reorderFeedback.removeListener(_refresh);
    scroll.dispose();
    super.dispose();
  }

  Future<void> perform(Future<dynamic> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = inputErrorMessage(e));
    }
  }

  void expand(String id) => setState(() {
    expanded = expanded == null ? id : null;
  });

  Widget action(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool primary = false,
  }) => Semantics(
    label: label,
    button: true,
    onTap: onTap,
    excludeSemantics: true,
    child: Material(
      color: primary
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Theme.of(context).colorScheme.outline),
      ),
      elevation: 4,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          key: ValueKey(
            'phone-action-${label.toLowerCase().replaceAll(' ', '-')}',
          ),
          width: 56,
          height: 56,
          child: Icon(
            icon,
            size: 25,
            color: primary
                ? Theme.of(context).colorScheme.onPrimaryContainer
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    ),
  );

  Future<void> _startTurn() async {
    final target = player;
    final session = widget.controller.session;
    final affected = target.tokens
        .where((t) => t.tapped > 0 || t.summoningSick > 0)
        .length;
    if (affected == 0) return;
    widget.onCancelGestures();
    widget.onInputLock(true);
    try {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Start turn?'),
          content: Text(
            '${_identity(target)}\n\nUntap tokens and clear summoning sickness for this seat only.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Start turn'),
            ),
          ],
        ),
      );
      if (accepted == true &&
          mounted &&
          widget.active &&
          widget.playerId == target.id &&
          widget.controller.session.id == session.id &&
          widget.controller.session.generation == session.generation) {
        await perform(() => widget.board.startTurn(target.id));
      }
    } finally {
      if (mounted) widget.onInputLock(false);
    }
  }

  Future<void> _boardActions() async {
    final seat = player;
    final session = widget.controller.session;
    widget.onCancelGestures();
    widget.onInputLock(true);
    try {
      final action = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text('Board actions · ${_identity(seat)}'),
          children: [
            for (final (action, label) in [
              ('untap', 'Untap all tokens'),
              ('clear_sickness', 'Clear summoning sickness'),
              ('plus_one', '+1/+1 to all creature tokens'),
              ('minus_one', '−1/−1 to all creature tokens'),
            ])
              SimpleDialogOption(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                onPressed: () => Navigator.pop(context, action),
                child: Text(label),
              ),
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
      if (action != null &&
          mounted &&
          widget.active &&
          widget.playerId == seat.id &&
          widget.controller.session.id == session.id &&
          widget.controller.session.generation == session.generation) {
        await perform(() => widget.board.bulk(seat.id, action));
      }
    } finally {
      if (mounted) widget.onInputLock(false);
    }
  }

  Widget moreMenu() {
    Widget row(
      IconData icon,
      String label,
      VoidCallback? onTap, {
      String? subtitle,
    }) => ListTile(
      dense: true,
      minVerticalPadding: 8,
      leading: Icon(icon, size: 22),
      title: Text(label),
      subtitle: subtitle == null ? null : Text(subtitle),
      onTap: onTap == null
          ? null
          : () {
              setState(() => moreOpen = false);
              onTap();
            },
    );
    return Material(
      key: const ValueKey('phone-more-menu'),
      elevation: 8,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280, maxHeight: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              row(
                ManaIcons.untap,
                'Start turn',
                player.tokens.any((t) => t.tapped > 0 || t.summoningSick > 0)
                    ? _startTurn
                    : null,
                subtitle:
                    player.tokens.any(
                      (t) => t.tapped > 0 || t.summoningSick > 0,
                    )
                    ? _identity(player)
                    : 'Nothing to untap or clear',
              ),
              row(
                Icons.style_outlined,
                'Board summary',
                () => widget.onOpen(WorkspacePage.tokenSummary),
              ),
              if (player.tokens.isNotEmpty)
                row(Icons.tune, 'Board actions', _boardActions),
              row(
                Icons.inventory_2_outlined,
                'Saved setups',
                () => widget.onOpen(WorkspacePage.presets),
              ),
              if (_hideLife)
                row(
                  Icons.grid_view_outlined,
                  'Damage & counters',
                  () => widget.onOpen(WorkspacePage.commanderDamage),
                ),
              row(
                Icons.rule_outlined,
                'Rules',
                () => widget.onOpen(WorkspacePage.rules),
              ),
              row(
                Icons.edit_outlined,
                'Seat settings',
                () => widget.onOpen(WorkspacePage.player),
              ),
              const Divider(height: 1),
              row(
                Icons.tune,
                'Game tools',
                () => widget.onOpen(WorkspacePage.tableHub),
              ),
              row(
                Icons.history,
                'Game history & undo',
                () => widget.onOpen(WorkspacePage.history),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = player;
    final profile = widget.controller.profile(p.seatId);
    final visible = widget.reorderFeedback.utilities;
    final tokens = widget.reorderFeedback.tokens;
    final epoch = Object.hash(
      widget.interactionEpoch,
      widget.active,
      moreOpen,
      p.generation,
      widget.controller.session.generation,
    );
    final seatControl = TextButton(
      key: const ValueKey('phone-my-seat'),
      onPressed: widget.inputLocked ? null : widget.onChooseSeat,
      style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              profile.name,
              semanticsLabel: 'My seat: ${_identity(p)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ExcludeSemantics(
            child: Text(' · Seat ${widget.controller.session.seatNumber(p)}'),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.expand_more, size: 16),
        ],
      ),
    );
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Column(
      key: const ValueKey('phone-player-one'),
      children: [
        GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: moreOpen ? () => setState(() => moreOpen = false) : null,
          child: IgnorePointer(
            ignoring: moreOpen,
            child: _hideLife
                ? Center(
                    key: const ValueKey('phone-seat-only-header'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 42),
                      child: seatControl,
                    ),
                  )
                : _LifePanel(
                    phone: true,
                    compose: (surface) => surface,
                    twoPlayer: false,
                    hubNotchScale: 0,
                    height: MediaQuery.textScalerOf(context).scale(14) > 21
                        ? 174
                        : 158,
                    phoneSeatControl: seatControl,
                    centerNotch: 0,
                    centerNotchAtStart: false,
                    player: p,
                    profile: profile,
                    controller: widget.controller,
                    epoch: epoch,
                    onOpen: widget.onOpen,
                    lifeFeedback: feedback,
                    onChange: (delta) async {
                      await feedback.adjust(delta);
                    },
                  ),
          ),
        ),
        if (widget.controller.recoveryMessage != null ||
            (widget.controller.error != null &&
                error == null &&
                feedback.error == null))
          Material(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Row(
              children: [
                const SizedBox(width: 8),
                const Icon(Icons.info_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.controller.error ??
                        widget.controller.recoveryStatus?.phoneMessage ??
                        widget.controller.recoveryMessage!,
                    maxLines: 3,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    final controller = widget.controller;
                    final status = controller.recoveryStatus;
                    final observedAt = controller.recoveryObservedAt;
                    if (controller.error != null ||
                        status == null ||
                        observedAt == null) {
                      widget.onOpen(WorkspacePage.settings);
                      return;
                    }
                    unawaited(
                      showTableRecoveryDetails(
                        context,
                        category: status.openedEarlier
                            ? 'Recovered earlier table save'
                            : 'Recovered usable table save',
                        observedAt: observedAt,
                      ),
                    );
                  },
                  child: const Text('Details'),
                ),
              ],
            ),
          ),
        if (error != null || feedback.error != null)
          Material(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(feedback.error ?? error!),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    feedback.clearError();
                    setState(() => error = null);
                  },
                  icon: const Icon(
                    Icons.close,
                    semanticLabel: 'Dismiss save warning',
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: DragBoundary(
                  child: CustomScrollView(
                    key: const PageStorageKey('phone-player-one-scroll'),
                    controller: scroll,
                    slivers: [
                      SliverReorderableList(
                        itemCount: visible.length,
                        proxyDecorator: (child, index, animation) =>
                            Material(elevation: 5, child: child),
                        onReorder: (old, next) => perform(
                          () => widget.reorderFeedback.reorderUtilities(
                            old,
                            next,
                          ),
                        ),
                        itemBuilder: (context, index) {
                          final u = visible[index];
                          return ReorderableDelayedDragStartListener(
                            key: ValueKey('phone-utility-${u.id}'),
                            index: index,
                            enabled: expanded == null,
                            child: _UtilityRow(
                              phone: true,
                              compactSpacing: true,
                              interactionEpoch: epoch,
                              utility: u,
                              player: p,
                              board: widget.board,
                              onRemove: () => perform(() async {
                                await widget.board.removeUtility(p.id, u.id);
                                if (mounted && expanded == u.id) {
                                  setState(() => expanded = null);
                                }
                              }),
                              onTempt: () => perform(
                                () => RingService(
                                  widget.controller,
                                ).tempt(p.id, u.id),
                              ),
                              onOpen: () =>
                                  widget.onOpen(WorkspacePage.utilities, u.id),
                              onChange: (delta, id) => perform(
                                () => widget.board.adjustUtility(
                                  p.id,
                                  u.id,
                                  delta,
                                  commandId: id,
                                ),
                              ),
                              onResetProwess: (id) => perform(
                                () => widget.board.resetProwess(
                                  p.id,
                                  u.id,
                                  commandId: id,
                                ),
                              ),
                              onToggle: () => perform(
                                () => widget.board.toggleUtility(p.id, u.id),
                              ),
                              onMana: (mana, delta, id) => perform(
                                () => widget.controller.adjustMana(
                                  p.id,
                                  mana,
                                  delta,
                                  commandId: id,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      if (tokens.isEmpty)
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: 160,
                            child: _EmptyLane(
                              icon: Icons.style_outlined,
                              text: 'Your token board',
                              action: 'Add a token',
                              onTap: () => widget.onOpen(WorkspacePage.tokens),
                            ),
                          ),
                        )
                      else
                        SliverReorderableList(
                          itemCount: tokens.length,
                          onReorder: (old, next) => perform(
                            () =>
                                widget.reorderFeedback.reorderTokens(old, next),
                          ),
                          itemBuilder: (context, index) {
                            final token = tokens[index];
                            return ReorderableDelayedDragStartListener(
                              key: ValueKey('phone-token-${token.id}'),
                              index: index,
                              enabled: expanded == null,
                              child: TabletTokenCard(
                                token: token,
                                interactionEpoch: epoch,
                                player: p,
                                board: widget.board,
                                playerName: profile.name,
                                quarterTurns: 0,
                                expanded: expanded == token.id,
                                onExpand: () => expand(token.id),
                                onOpenDetailed: (page) =>
                                    widget.onOpen(page, token.id),
                                onInputLock: widget.onInputLock,
                              ),
                            );
                          },
                        ),
                      // Trailing scroll clearance only: no leading/header spacer.
                      const SliverToBoxAdapter(child: SizedBox(height: 88)),
                    ],
                  ),
                ),
              ),
              if (moreOpen) ...[
                Positioned.fill(
                  child: GestureDetector(
                    excludeFromSemantics: true,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => moreOpen = false),
                    child: const ColoredBox(color: Color(0x22000000)),
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 80,
                  top: 8,
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: moreMenu(),
                  ),
                ),
              ],
              if (!keyboard && !widget.inputLocked)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      action(Icons.more_horiz, 'More', () {
                        widget.onCancelGestures();
                        setState(() => moreOpen = !moreOpen);
                      }),
                      const SizedBox(width: 8),
                      action(Icons.widgets_outlined, 'Utilities', () {
                        setState(() => moreOpen = false);
                        if (visible.isNotEmpty &&
                            scroll.hasClients &&
                            scroll.offset > 8) {
                          unawaited(
                            scroll.animateTo(
                              0,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                            ),
                          );
                        } else {
                          widget.onOpen(WorkspacePage.utilities);
                        }
                      }),
                      const SizedBox(width: 8),
                      action(Icons.add, 'Add token', () {
                        setState(() => moreOpen = false);
                        widget.onOpen(WorkspacePage.tokens);
                      }, primary: true),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
