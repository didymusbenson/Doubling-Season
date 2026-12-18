import 'dart:async';
import 'dart:math' as math;
import 'package:doubling_season/widgets/mana/mana_icons.dart';
import 'package:doubling_season/widgets/mana/mana_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import '../domain/table_state.dart';
import '../domain/input_validation.dart';
import '../state/table_controller.dart';
import '../services/tablet_catalog.dart';
import '../features/board_service.dart';
import '../features/ring_service.dart';
import 'workspace/table_workspace.dart';
import 'table_artwork.dart';
import 'table_recovery_details.dart';
import 'seat_layout_policy.dart';
import 'tablet_token_card.dart';
import 'token_modifier_button.dart';
import 'player_tools_fab.dart';
import 'half_stepper.dart';
import 'life_tap_feedback.dart';
import 'control_previews.dart';
import 'prowess_feedback.dart';
import 'board_reorder_feedback.dart';
import 'gesture_total.dart';
import 'table_mana_icons.dart';
import 'biohazard_icon.dart';
import 'ring_inline.dart';
import 'utility_art_caption.dart';
import 'commander_ledger.dart';
import 'utility_inline_actions.dart';

part 'phone_player_view.dart';

// The exposed table separates player spaces without a painted border.
const _playerRiverWidth = 8.0;
const _playerCornerRadius = 14.0;

/// The table is composed in seat-local coordinates, then oriented toward each
/// player. Tokens remain on the physical outer edge in the four-slot layout.
class TableScreen extends StatefulWidget {
  final TableController controller;
  final bool enablePhonePresentation;
  final bool compactPlayerOne;
  const TableScreen({
    super.key,
    required this.controller,
    this.enablePhonePresentation = false,
    this.compactPlayerOne = false,
  });
  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen>
    with SingleTickerProviderStateMixin {
  late final TabletCatalog catalog = TabletCatalog(widget.controller);
  late final BoardService board = BoardService(widget.controller, catalog);
  // A saving/idle transition only changes the hub's accessibility label.
  // Do not rebuild/re-layout the board or its inactive seats on queue entry.
  late final _boardView = ValueNotifier(_boardSnapshot);
  (TabletState, String?, String?) get _boardSnapshot => (
    widget.controller.state,
    widget.controller.error,
    widget.controller.recoveryMessage,
  );
  void _syncBoard() => _boardView.value = _boardSnapshot;
  bool modalOpen = false;
  bool phoneVisited = false;

  PlayerState get _focusedPhonePlayer {
    final c = widget.controller;
    final preferred = c.state.settings[phoneSeatPreference];
    return c.session.players.firstWhere(
      (seat) => seat.seatId == preferred,
      orElse: () => c.session.players.first,
    );
  }

  Future<void> _choosePhoneSeat() async {
    if (!widget.compactPlayerOne || modalOpen) return;
    final c = widget.controller;
    final session = c.session;
    final current = _focusedPhonePlayer;
    final players = [...session.players]
      ..sort((a, b) => a.slot.compareTo(b.slot));
    _cancelActivePointers();
    setInputLock(true);
    var openTools = false;
    try {
      final selected = await showModalBottomSheet<({String? seat, bool tools})>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final hideLife = c.state.settings[phoneHideLifePreference] == true;
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .8,
                ),
                child: ListView(
                  key: const ValueKey('phone-seat-list'),
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'My seat',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        Flexible(
                          child: TextButton.icon(
                            key: const ValueKey('phone-seat-table-tools'),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(44, 44),
                            ),
                            icon: const Icon(Icons.tune, size: 18),
                            label: const Text('Table tools'),
                            onPressed: () => Navigator.pop(context, (
                              seat: null,
                              tools: true,
                            )),
                          ),
                        ),
                      ],
                    ),
                    const Text(
                      'Show one seat on this phone. Tokens and seat settings stay with their original seats.',
                    ),
                    const SizedBox(height: 8),
                    for (final player in players)
                      ListTile(
                        key: ValueKey('phone-focus-seat-${player.seatId}'),
                        leading: Icon(
                          player.seatId == current.seatId
                              ? Icons.check_circle
                              : Icons.event_seat_outlined,
                        ),
                        title: Text(c.profile(player.seatId).name),
                        subtitle: Text(
                          [
                            'Seat ${session.seatNumber(player)}',
                            if (!hideLife) '${player.life} life',
                            '${player.tokens.length} token stacks',
                          ].join(' · '),
                        ),
                        selected: player.seatId == current.seatId,
                        onTap: () => Navigator.pop(context, (
                          seat: player.seatId,
                          tools: false,
                        )),
                      ),
                    const Divider(height: 1),
                    SwitchListTile(
                      key: const ValueKey('phone-hide-life-tracker'),
                      title: const Text('Hide life tracker'),
                      value: hideLife,
                      onChanged: c.busy
                          ? null
                          : (value) => c.updateState(
                              'Change phone life tracker visibility',
                              (draft) {
                                if (value) {
                                  draft.settings[phoneHideLifePreference] =
                                      true;
                                } else {
                                  draft.settings.remove(
                                    phoneHideLifePreference,
                                  );
                                }
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      openTools = selected?.tools ?? false;
      final seat = selected?.seat;
      if (seat != null &&
          seat != current.seatId &&
          mounted &&
          widget.compactPlayerOne &&
          c.session.id == session.id &&
          c.session.generation == session.generation) {
        await c.updateState(
          'Choose phone seat',
          (draft) {
            if (!draft.session.players.any((p) => p.seatId == seat)) {
              throw StateError('That seat is no longer in this game.');
            }
            draft.settings[phoneSeatPreference] = seat;
          },
          expectedSessionId: session.id,
          expectedGeneration: session.generation,
        );
      }
    } finally {
      if (mounted) setInputLock(false);
    }
    if (openTools && mounted && widget.compactPlayerOne) {
      await open(WorkspacePage.tableHub);
    }
  }

  Size lastTabletSize = const Size(900, 700);
  Size lastPhoneSize = const Size(390, 844);
  final Map<String, LifeTapFeedback> _presentationLife = {};
  final Map<String, BoardReorderFeedback> _presentationOrder = {};
  BoardReorderFeedback _orderFor(PlayerState player) =>
      _presentationOrder.putIfAbsent(
        '${widget.controller.session.id}:${player.id}',
        () => BoardReorderFeedback(board, playerId: player.id),
      );
  int _presentationSerial = 0;
  final Set<int> _activePointers = {};
  void _cancelActivePointers() {
    for (final pointer in _activePointers.toList()) {
      GestureBinding.instance.cancelPointer(pointer);
    }
    _activePointers.clear();
  }

  LifeTapFeedback _feedbackFor(PlayerState player) =>
      _presentationLife.putIfAbsent(
        '${widget.controller.session.id}:${player.id}',
        () => LifeTapFeedback(widget.controller, playerId: player.id),
      );
  int interactionEpoch = 0;
  final drawerController = GameDrawerController();
  final drawerWorkspaceKey = GlobalKey(debugLabel: 'game-drawer-shell');
  late final AnimationController drawerAnimation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 220),
    upperBound: 1.025,
  );
  bool drawerMounted = false;
  WorkspacePage drawerPage = WorkspacePage.tableHub;

  Future<void> _closeDrawer() async {
    await drawerController.close();
  }

  void _drawerClosed() {
    drawerAnimation
        .animateBack(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        )
        .then((_) {
          if (mounted && drawerAnimation.isDismissed) {
            setState(() {
              drawerMounted = false;
              interactionEpoch++;
            });
          }
        });
  }

  void _openDrawer(WorkspacePage page) {
    if (drawerMounted) {
      if (drawerAnimation.status == AnimationStatus.reverse) return;
      unawaited(drawerController.open(page));
      return;
    }
    setState(() {
      drawerMounted = true;
      drawerPage = page;
      interactionEpoch++;
    });
    drawerAnimation.animateTo(
      1,
      duration: const Duration(milliseconds: 320),
      curve: _DrawerSpringCurve(),
    );
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncBoard);
    unawaited(catalog.load());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncBoard);
    _boardView.dispose();
    drawerAnimation.dispose();
    for (final feedback in _presentationLife.values) {
      feedback.dispose();
    }
    for (final feedback in _presentationOrder.values) {
      feedback.dispose();
    }
    catalog.dispose();
    super.dispose();
  }

  void setInputLock(bool locked) {
    if (!mounted) return;
    setState(() {
      modalOpen = locked;
      interactionEpoch++;
    });
  }

  Future<void> open(
    WorkspacePage page, {
    PlayerState? player,
    String? itemId,
    int turns = 0,
  }) async {
    if (modalOpen) return;
    if (isGameDrawerPage(page) && !widget.compactPlayerOne) {
      _openDrawer(page);
      return;
    }
    if (drawerMounted) return;
    setState(() {
      modalOpen = true;
      interactionEpoch++;
    });
    await showTableWorkspace(
      context,
      widget.controller,
      catalog: catalog,
      seatId: player?.id,
      quarterTurns: turns,
      initialPage: page,
      itemId: itemId,
    );
    if (mounted) {
      setState(() {
        modalOpen = false;
        interactionEpoch++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Scaffold(
      body: SafeArea(
        child: Listener(
          onPointerDown: (event) => _activePointers.add(event.pointer),
          onPointerUp: (event) => _activePointers.remove(event.pointer),
          onPointerCancel: (event) => _activePointers.remove(event.pointer),
          child: ListenableBuilder(
            listenable: Listenable.merge([_boardView, drawerAnimation]),
            builder: (context, _) => _presentations(
              context,
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 650 ||
                      constraints.maxHeight < 480) {
                    if (drawerMounted) {
                      return Center(
                        child: SizedBox(
                          width: math.min(480, constraints.maxWidth),
                          child: GameDrawerWorkspace(
                            key: drawerWorkspaceKey,
                            controller: controller,
                            catalog: catalog,
                            drawerController: drawerController,
                            initialPage: drawerPage,
                            onClose: _drawerClosed,
                          ),
                        ),
                      );
                    }
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(40),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.tablet_mac, size: 60),
                            const SizedBox(height: 20),
                            const Text(
                              'Give your table a little more room',
                              style: TextStyle(fontSize: 24),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Enlarge this window or rotate your tablet to see every player. Your game is saved.',
                              textAlign: TextAlign.center,
                            ),
                            TextButton(
                              onPressed: () => open(WorkspacePage.settings),
                              child: const Text('Settings'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final session = controller.session;
                  final two = session.players.length == 2;
                  final seatRows = session.seatRows;
                  final mostSeats = seatRows
                      .map((row) => row.length)
                      .reduce(math.max);
                  // Decide from the settled seat geometry, not the changing
                  // drawer opening. Resizing is allowed; drawer animation must
                  // never flip a player's view underneath a gesture.
                  final horizontalDrawer =
                      two ||
                      session.players.length >= 5 ||
                      SeatLayoutPolicy.useLocalViews(
                        width:
                            (constraints.maxWidth -
                                (mostSeats - 1) * _playerRiverWidth) /
                            mostSeats,
                        textScaler: MediaQuery.textScalerOf(context),
                      );
                  // Wide four-seat landscape moves both full-width halves
                  // outward; narrower local views already use a horizontal tray.
                  final translateFourSeats =
                      session.players.length == 4 &&
                      constraints.maxWidth > constraints.maxHeight &&
                      !horizontalDrawer;
                  final progress = drawerAnimation.value;
                  final drawerWidth = math.min(
                    480.0,
                    constraints.maxWidth * .4 - 12,
                  );
                  final gap = drawerWidth * progress;

                  // Share a single screen-space anchor between each control
                  // and the matching life-surface cutout while full seats slide.
                  final centerX = constraints.maxWidth / 2;
                  final flankInset = translateFourSeats
                      ? 54.0 * (1 - progress.clamp(0.0, 1.0))
                      : 54.0;
                  final diceX = centerX - gap / 2 - flankInset;
                  final menuX = centerX + gap / 2;
                  final dayNightX = menuX + 54;
                  final halfShift = translateFourSeats
                      ? math.max(0.0, (gap - _playerRiverWidth) / 2)
                      : 0.0;

                  Widget seat(PlayerState player, {double opening = 0}) {
                    final turns = session.quarterTurnsFor(player);
                    final tokenLeft =
                        two ||
                        player.slot == 0 ||
                        player.slot == 2 ||
                        player.slot == 4;
                    final rowPlayers = seatRows.firstWhere(
                      (row) => row.contains(player),
                    );
                    final rowIndex = rowPlayers.indexOf(player);
                    final seatWidth =
                        (constraints.maxWidth -
                            (rowPlayers.length - 1) * _playerRiverWidth) /
                        rowPlayers.length;
                    final seatLeft =
                        rowIndex * (seatWidth + _playerRiverWidth) +
                        (rowIndex == 0 ? -halfShift : halfShift);
                    // A cutout follows its real control across the opening.
                    // The opposite row must fill back in as that control leaves.
                    final sharedCenters = horizontalDrawer && !two
                        ? [
                            for (final delta in [-54.0, 0.0, 54.0])
                              Offset(
                                turns == 0
                                    ? constraints.maxWidth / 2 +
                                          delta -
                                          seatLeft
                                    : seatWidth -
                                          (constraints.maxWidth / 2 +
                                              delta -
                                              seatLeft),
                                -_playerRiverWidth / 2 -
                                    ((delta == -54) == (turns == 0)
                                        ? opening
                                        : 0),
                              ),
                          ]
                        : translateFourSeats
                        ? [
                            for (final x in [diceX, menuX, dayNightX])
                              Offset(
                                turns == 0
                                    ? x - seatLeft
                                    : seatWidth - (x - seatLeft),
                                -_playerRiverWidth / 2,
                              ),
                          ]
                        : <Offset>[];
                    return _PlayerSpace(
                      seamControlCenters: sharedCenters,
                      key: ValueKey(player.id),
                      controller: controller,
                      board: board,
                      player: player,
                      reorderFeedback: _orderFor(player),
                      sharedLifeFeedback: widget.enablePhonePresentation
                          ? _feedbackFor(player)
                          : null,
                      turns: turns,
                      tokenLeft: tokenLeft,
                      centerNotch: horizontalDrawer ? 0 : 30,
                      centerNotchAtStart: two || !tokenLeft,
                      twoPlayerLayout: two,
                      interactionEpoch: interactionEpoch,
                      drawerShift: horizontalDrawer || translateFourSeats
                          ? 0
                          : gap / 2,
                      drawerOpen: drawerMounted,
                      onCloseDrawer: _closeDrawer,
                      onInputLock: setInputLock,
                      onOpen: (page, [itemId]) => open(
                        page,
                        player: player,
                        itemId: itemId,
                        turns: turns,
                      ),
                    );
                  }

                  Widget slot(int number) {
                    final players = controller.session.players.where(
                      (p) => p.slot == number,
                    );
                    if (players.isNotEmpty) return seat(players.first);
                    return RotatedBox(
                      quarterTurns: number == 1 || number == 2 ? 2 : 0,
                      child: Transform.translate(
                        offset: Offset(
                          (number == 0 || number == 2 ? -1 : 1) * gap / 2,
                          0,
                        ),
                        child: ClipRRect(
                          key: ValueKey('empty-space-clip-$number'),
                          borderRadius: BorderRadius.circular(
                            _playerCornerRadius,
                          ),
                          child: Material(
                            color: Theme.of(context).colorScheme.surface,
                            child: IgnorePointer(
                              ignoring: drawerMounted,
                              child: ExcludeSemantics(
                                excluding: drawerMounted,
                                child: Opacity(
                                  key: ValueKey('empty-table-controls-$number'),
                                  opacity: (1 - progress * 3).clamp(0.0, 1.0),
                                  child: _EmptyControlSpace(
                                    onOpen: (page) => open(
                                      page,
                                      turns: number == 1 || number == 2 ? 2 : 0,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: [
                      if (controller.error != null ||
                          controller.recoveryMessage != null)
                        Material(
                          color: Theme.of(context).colorScheme.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.info_outline, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    controller.error ??
                                        controller.recoveryMessage!,
                                    maxLines: 3,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => open(WorkspacePage.settings),
                                  child: const Text('Details'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, table) {
                            // Two opposing full-width seats open their shared
                            // horizontal seam. A vertical channel would cut through
                            // both 60% token lanes instead of their life rails.
                            final horizontalExtent = math.min(
                              table.maxHeight > table.maxWidth
                                  ? (table.maxHeight * .5).clamp(440.0, 600.0)
                                  : 440.0,
                              // Even at minimum height, show one complete menu
                              // action below the attached header and handle clearance.
                              math.max(
                                _TwoPlayerControlsGeometry.minimumOpening,
                                table.maxHeight - 403,
                              ),
                            );
                            final opening = horizontalDrawer
                                ? horizontalExtent * progress
                                : gap;
                            final notchScale = horizontalDrawer
                                ? progress.clamp(0.0, 1.0)
                                : translateFourSeats
                                ? 0.0
                                : 1.0;
                            final twoPlayerControls =
                                _TwoPlayerControlsGeometry(
                                  Size(table.maxWidth, table.maxHeight),
                                  opening,
                                );
                            Widget moveHalf(Widget child, int index) =>
                                Transform.translate(
                                  offset: Offset(
                                    index == 0 ? -halfShift : halfShift,
                                    0,
                                  ),
                                  child: child,
                                );
                            Widget row(
                              List<PlayerState?> players,
                              int rowIndex,
                            ) => Row(
                              children: [
                                for (var i = 0; i < players.length; i++) ...[
                                  if (i > 0)
                                    SizedBox(
                                      key: ValueKey(
                                        'player-river-$rowIndex-$i',
                                      ),
                                      width: _playerRiverWidth,
                                    ),
                                  Expanded(
                                    child: moveHalf(
                                      players[i] == null
                                          ? slot(
                                              rowIndex == 0
                                                  ? [1, 2][i]
                                                  : [0, 3][i],
                                            )
                                          : seat(players[i]!, opening: opening),
                                      i,
                                    ),
                                  ),
                                ],
                              ],
                            );
                            final workspace = GameDrawerWorkspace(
                              key: drawerWorkspaceKey,
                              controller: controller,
                              catalog: catalog,
                              drawerController: drawerController,
                              initialPage: drawerPage,
                              onClose: _drawerClosed,
                            );
                            return Stack(
                              key: const ValueKey('table-surface'),
                              children: [
                                const Positioned.fill(
                                  child: ColoredBox(
                                    key: ValueKey('table-river-background'),
                                    color: Colors.black,
                                  ),
                                ),
                                if (drawerMounted)
                                  Positioned.fill(
                                    key: const ValueKey('table-drawer-surface'),
                                    child: IgnorePointer(
                                      child: CustomPaint(
                                        painter: _DrawerSurfacePainter(
                                          opening,
                                          Theme.of(context).colorScheme.surface,
                                          horizontal: horizontalDrawer,
                                          notchScale: notchScale,
                                        ),
                                      ),
                                    ),
                                  ),
                                if (drawerMounted)
                                  Positioned(
                                    key: const ValueKey('table-drawer-layer'),
                                    left: horizontalDrawer
                                        ? 0
                                        : (table.maxWidth - drawerWidth) / 2,
                                    top: horizontalDrawer
                                        ? (table.maxHeight - horizontalExtent) /
                                              2
                                        : 0,
                                    bottom: horizontalDrawer ? null : 0,
                                    width: horizontalDrawer
                                        ? table.maxWidth
                                        : drawerWidth,
                                    height: horizontalDrawer
                                        ? horizontalExtent
                                        : null,
                                    child: ClipRect(
                                      clipper: _DrawerRevealClipper(
                                        opening,
                                        horizontal: horizontalDrawer,
                                      ),
                                      child: IgnorePointer(
                                        ignoring:
                                            drawerAnimation.status ==
                                            AnimationStatus.reverse,
                                        child: ExcludeSemantics(
                                          excluding:
                                              drawerAnimation.status !=
                                              AnimationStatus.completed,
                                          child: Semantics(
                                            identifier: 'game-drawer',
                                            container: true,
                                            explicitChildNodes: true,
                                            label: 'Game drawer',
                                            child: horizontalDrawer
                                                ? Padding(
                                                    key: const ValueKey(
                                                      'two-player-drawer-content-clearance',
                                                    ),
                                                    padding:
                                                        _TwoPlayerControlsGeometry
                                                            .drawerContentInsets,
                                                    child: workspace,
                                                  )
                                                : workspace,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned.fill(
                                  key: const ValueKey('table-board-layer'),
                                  child: ClipPath(
                                    key: const ValueKey('drawer-board-mask'),
                                    clipper: _DrawerBoardClipper(
                                      gap: opening,
                                      // Translated full seats already leave
                                      // the opening clear. Clip only to the
                                      // perimeter in that layout, never the
                                      // new rounded inner edges.
                                      enabled:
                                          drawerMounted && !translateFourSeats,
                                      horizontal: horizontalDrawer,
                                      notchScale: notchScale,
                                    ),
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: Transform.translate(
                                            offset: Offset(
                                              0,
                                              horizontalDrawer && !two
                                                  ? -opening / 2
                                                  : 0,
                                            ),
                                            child: row(seatRows[0], 0),
                                          ),
                                        ),
                                        SizedBox(
                                          key: const ValueKey(
                                            'player-horizontal-river',
                                          ),
                                          height: two
                                              ? opening + _playerRiverWidth
                                              : _playerRiverWidth,
                                        ),
                                        Expanded(
                                          child: Transform.translate(
                                            offset: Offset(
                                              0,
                                              horizontalDrawer && !two
                                                  ? opening / 2
                                                  : 0,
                                            ),
                                            child: row(seatRows[1], 1),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (drawerMounted)
                                  Positioned.fill(
                                    key: const ValueKey('table-drawer-walls'),
                                    child: IgnorePointer(
                                      child: CustomPaint(
                                        painter: _DrawerWallPainter(
                                          opening,
                                          Colors.black,
                                          horizontal: horizontalDrawer,
                                          notchScale: notchScale,
                                        ),
                                      ),
                                    ),
                                  ),
                                // Two-seat controls stay center-stage and follow
                                // the horizontal walls. First-card content clears
                                // their overhang while artwork reaches the seam.
                                Positioned(
                                  key: const ValueKey('table-dice-layer'),
                                  left: horizontalDrawer
                                      ? twoPlayerControls.dice.dx - 22
                                      : diceX - 22,
                                  top: horizontalDrawer
                                      ? twoPlayerControls.dice.dy - 22
                                      : table.maxHeight / 2 - 22,
                                  child: _SharedTableControl(
                                    controlKey: const ValueKey('shared-dice'),
                                    label: 'Roll dice',
                                    enabled:
                                        drawerAnimation.status !=
                                        AnimationStatus.reverse,
                                    icon: Icons.casino_outlined,
                                    onTap: () => open(WorkspacePage.dice),
                                  ),
                                ),
                                Positioned(
                                  key: const ValueKey('table-day-night-layer'),
                                  left: horizontalDrawer
                                      ? twoPlayerControls.dayNight.dx - 22
                                      : dayNightX - 22,
                                  top: horizontalDrawer
                                      ? twoPlayerControls.dayNight.dy - 22
                                      : table.maxHeight / 2 - 22,
                                  child: _DayNightControl(
                                    controller: controller,
                                  ),
                                ),
                                Positioned(
                                  key: const ValueKey('table-menu-layer'),
                                  // One whole Menu target follows the lower wall
                                  // in two seats, and the right wall in 3/4 seats.
                                  left: horizontalDrawer
                                      ? twoPlayerControls.menu.dx - 26
                                      : menuX - 26,
                                  top: horizontalDrawer
                                      ? twoPlayerControls.menu.dy - 26
                                      : (table.maxHeight - 52) / 2,
                                  child: _GameHub(
                                    key: const ValueKey(
                                      'central-game-controls',
                                    ),
                                    controller: controller,
                                    twoPlayer: two,
                                    expanded: drawerMounted,
                                    onPressed: () => drawerMounted
                                        ? _closeDrawer()
                                        : open(WorkspacePage.tableHub),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _presentations(BuildContext context, Widget tablet) {
    final activeOrderKeys = widget.controller.session.players
        .map((p) => '${widget.controller.session.id}:${p.id}')
        .toSet();
    if (_presentationOrder.keys.any((key) => !activeOrderKeys.contains(key))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final key in _presentationOrder.keys.toList()) {
          if (!activeOrderKeys.contains(key)) {
            _presentationOrder.remove(key)?.dispose();
          }
        }
      });
    }
    if (!widget.enablePhonePresentation) return tablet;
    if (widget.compactPlayerOne) phoneVisited = true;
    final phonePlayer = _focusedPhonePlayer;
    final activeLifeKeys = widget.controller.session.players
        .map((p) => '${widget.controller.session.id}:${p.id}')
        .toSet();
    if (_presentationLife.keys.any((key) => !activeLifeKeys.contains(key))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final key in _presentationLife.keys.toList()) {
          if (!activeLifeKeys.contains(key)) {
            _presentationLife.remove(key)?.dispose();
          }
        }
      });
    }
    // Keep visited presentation trees alive: inline drafts and scroll anchors
    // belong to their stable items, not to a disposable viewport mode.
    return LayoutBuilder(
      builder: (context, bounds) {
        final size = bounds.biggest;
        if (widget.compactPlayerOne) {
          lastPhoneSize = size;
        } else {
          lastTabletSize = size;
        }
        Widget retain(Widget child, Size layout, bool active) => OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: layout.width,
          maxWidth: layout.width,
          minHeight: layout.height,
          maxHeight: layout.height,
          child: SizedBox(
            width: layout.width,
            height: layout.height,
            child: TickerMode(enabled: active, child: child),
          ),
        );
        return IndexedStack(
          index: widget.compactPlayerOne ? 1 : 0,
          children: [
            retain(tablet, lastTabletSize, !widget.compactPlayerOne),
            if (phoneVisited)
              retain(
                _PhonePlayerView(
                  controller: widget.controller,
                  board: board,
                  catalog: catalog,
                  playerId: phonePlayer.id,
                  reorderFeedback: _orderFor(phonePlayer),
                  lifeFeedback: _feedbackFor(phonePlayer),
                  onChooseSeat: _choosePhoneSeat,
                  interactionEpoch: interactionEpoch,
                  active: widget.compactPlayerOne,
                  inputLocked: modalOpen,
                  onCancelGestures: _cancelActivePointers,
                  onInputLock: setInputLock,
                  onOpen: (page, [itemId]) => open(
                    page,
                    player: isGameDrawerPage(page) ? null : phonePlayer,
                    itemId: itemId,
                  ),
                ),
                lastPhoneSize,
                widget.compactPlayerOne,
              )
            else
              const SizedBox.shrink(),
          ],
        );
      },
    );
  }

  @override
  void didUpdateWidget(covariant TableScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncBoard);
      widget.controller.addListener(_syncBoard);
      _syncBoard();
    }
    if (oldWidget.compactPlayerOne != widget.compactPlayerOne) {
      _cancelActivePointers();
      interactionEpoch++;
      final serial = ++_presentationSerial;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await dismissTableTransientForPresentationChange(context);
        if (!mounted || serial != _presentationSerial) return;
        drawerAnimation.value = 0;
        setState(() {
          drawerMounted = false;
          modalOpen = false;
          interactionEpoch++;
        });
      });
    }
  }
}

/// Shared geometry for the centered two-seat controls and their wall cutouts.
class _TwoPlayerControlsGeometry {
  _TwoPlayerControlsGeometry(Size size, double opening)
    : upper = size.center(Offset.zero) - Offset(0, opening / 2),
      lower = size.center(Offset.zero) + Offset(0, opening / 2);

  static const firstTokenContentInset = 30.0;
  static const flankRadius = 22.0;
  // Control insets + header + full menu target + existing body padding.
  static const minimumOpening = 26.0 + 30 + 56 + 92 + 24;
  // Keep scrolled rows and fixed headers clear of each circle's inward half,
  // with four pixels between the actual target and usable drawer viewport.
  static const drawerContentInsets = EdgeInsets.only(
    top: 22 + 4,
    bottom: 26 + 4,
  );
  final Offset upper, lower;
  Offset get dice => upper - const Offset(54, 0);
  Offset get menu => lower;
  Offset get dayNight => lower + const Offset(54, 0);
  Offset notch(int side) => side < 0 ? dice : lower;
}

/// Only the part of the actual centered flank control crossing into life is
/// excluded. This clip belongs to the rail viewport, so an inner short-rail
/// scroll cannot drag the clearance away from its stationary shared button.
class _TwoPlayerLifeControlClipper extends CustomClipper<Path> {
  const _TwoPlayerLifeControlClipper({
    required this.center,
    required this.enabled,
  });
  final Offset center;
  final bool enabled;

  @override
  Path getClip(Size size) {
    final rail = Path()..addRect(Offset.zero & size);
    if (!enabled) return rail;
    return Path.combine(
      PathOperation.difference,
      rail,
      Path()..addOval(
        Rect.fromCircle(
          center: center,
          radius: _TwoPlayerControlsGeometry.flankRadius,
        ),
      ),
    );
  }

  @override
  bool shouldReclip(_TwoPlayerLifeControlClipper old) =>
      center != old.center || enabled != old.enabled;
}

class _DrawerRevealClipper extends CustomClipper<Rect> {
  final double extent;
  final bool horizontal;
  const _DrawerRevealClipper(this.extent, {this.horizontal = false});
  @override
  Rect getClip(Size size) => horizontal
      ? Rect.fromLTWH(0, (size.height - extent) / 2, size.width, extent)
      : Rect.fromLTWH((size.width - extent) / 2, 0, extent, size.height);
  @override
  Rect getApproximateClipRect(Size size) => getClip(size);
  @override
  bool shouldReclip(_DrawerRevealClipper oldClipper) =>
      extent != oldClipper.extent || horizontal != oldClipper.horizontal;
}

class _DrawerWallPainter extends CustomPainter {
  final double gap;
  final Color color;
  final bool horizontal;
  final double notchScale;
  const _DrawerWallPainter(
    this.gap,
    this.color, {
    this.horizontal = false,
    this.notchScale = 1,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final side in [-1, 1]) {
      if (horizontal) {
        final notch = _TwoPlayerControlsGeometry(size, gap).notch(side);
        final x = notch.dx;
        final y = notch.dy;
        final radius = 30 * notchScale;
        final wall = Path()
          ..moveTo(0, y)
          ..lineTo(x - radius, y);
        if (radius > 0) {
          wall.arcTo(
            Rect.fromCircle(center: Offset(x, y), radius: radius),
            math.pi,
            -side * math.pi,
            false,
          );
        }
        wall.lineTo(size.width, y);
        canvas.drawPath(wall, paint);
      } else {
        final x = center.dx + side * gap / 2;
        final radius = 30 * notchScale;
        if (radius == 0) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
          continue;
        }
        final circle = Rect.fromCircle(
          center: Offset(x, center.dy),
          radius: radius,
        );
        final wall = Path()
          ..moveTo(x, 0)
          ..lineTo(x, center.dy - radius)
          ..arcTo(circle, -math.pi / 2, side * math.pi, false)
          ..lineTo(x, size.height);
        canvas.drawPath(wall, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DrawerWallPainter old) =>
      gap != old.gap ||
      color != old.color ||
      horizontal != old.horizontal ||
      notchScale != old.notchScale;
}

// Paint, wall outlines and board clipping share the centered two-seat opening.
// The first token's internal content inset clears its shallow wall notches;
// artwork continues underneath the intact controls to the player seam.
Path _drawerOpeningPath(
  Size size,
  double gap, {
  bool horizontal = false,
  double notchScale = 1,
}) {
  final center = size.center(Offset.zero);
  if (!horizontal) {
    final path = Path()
      ..addRect(Rect.fromLTWH(center.dx - gap / 2, 0, gap, size.height));
    final radius = 30 * notchScale;
    if (radius > 0) {
      for (final side in [-1, 1]) {
        path.addOval(
          Rect.fromCircle(
            center: center + Offset(side * gap / 2, 0),
            radius: radius,
          ),
        );
      }
    }
    return path;
  }
  final path = Path()
    ..addRect(Rect.fromLTWH(0, center.dy - gap / 2, size.width, gap));
  final radius = 30 * notchScale;
  if (radius > 0) {
    for (final side in [-1, 1]) {
      final notch = _TwoPlayerControlsGeometry(size, gap).notch(side);
      final x = notch.dx;
      final y = notch.dy;
      path.addPath(
        Path()
          ..addArc(
            Rect.fromCircle(center: Offset(x, y), radius: radius),
            math.pi,
            -side * math.pi,
          )
          ..close(),
        Offset.zero,
      );
    }
  }
  return path;
}

class _DrawerSurfacePainter extends CustomPainter {
  const _DrawerSurfacePainter(
    this.gap,
    this.color, {
    this.horizontal = false,
    this.notchScale = 1,
  });
  final double gap;
  final Color color;
  final bool horizontal;
  final double notchScale;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    _drawerOpeningPath(
      size,
      gap,
      horizontal: horizontal,
      notchScale: notchScale,
    ),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_DrawerSurfacePainter old) =>
      gap != old.gap ||
      color != old.color ||
      horizontal != old.horizontal ||
      notchScale != old.notchScale;
}

/// Fast settle with a small, bounded overshoot rather than elastic wobble.
class _DrawerSpringCurve extends Curve {
  @override
  double transformInternal(double t) {
    const overshoot = .8;
    final x = t - 1;
    return 1 + (overshoot + 1) * x * x * x + overshoot * x * x;
  }
}

/// Three/four seats reveal between their life rails. Two seats reveal the
/// horizontal seam while their full-width viewports make room vertically.
class _DrawerBoardClipper extends CustomClipper<Path> {
  final double gap;
  final bool enabled, horizontal;
  final double notchScale;
  const _DrawerBoardClipper({
    required this.gap,
    required this.enabled,
    this.horizontal = false,
    this.notchScale = 1,
  });
  @override
  Path getClip(Size size) {
    final board = Path()..addRect(Offset.zero & size);
    if (!enabled) return board;
    return Path.combine(
      PathOperation.difference,
      board,
      _drawerOpeningPath(
        size,
        gap,
        horizontal: horizontal,
        notchScale: notchScale,
      ),
    );
  }

  @override
  bool shouldReclip(_DrawerBoardClipper oldClipper) =>
      gap != oldClipper.gap ||
      enabled != oldClipper.enabled ||
      horizontal != oldClipper.horizontal ||
      notchScale != oldClipper.notchScale;
}

class _SharedTableControl extends StatelessWidget {
  final ValueKey<String> controlKey;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool active, enabled;
  final Color? backgroundColor, foregroundColor;
  const _SharedTableControl({
    required this.controlKey,
    required this.label,
    required this.icon,
    required this.onTap,
    this.onLongPress,
    this.active = true,
    this.enabled = true,
    this.backgroundColor,
    this.foregroundColor,
  });
  @override
  Widget build(BuildContext context) => Material(
    color:
        backgroundColor ??
        Theme.of(context).colorScheme.surfaceContainerHighest,
    shape: CircleBorder(
      side: BorderSide(
        color: foregroundColor ?? Theme.of(context).colorScheme.outline,
      ),
    ),
    clipBehavior: Clip.antiAlias,
    elevation: 3,
    child: Semantics(
      identifier: controlKey.value,
      label: label,
      button: true,
      enabled: enabled,
      onTap: enabled ? onTap : null,
      onLongPress: enabled ? onLongPress : null,
      customSemanticsActions: onLongPress == null
          ? null
          : {
              const CustomSemanticsAction(label: 'Clear Day/Night'):
                  onLongPress!,
            },
      excludeSemantics: true,
      child: InkWell(
        onTap: enabled ? onTap : null,
        onLongPress: enabled ? onLongPress : null,
        child: SizedBox(
          key: controlKey,
          width: 44,
          height: 44,
          child: Icon(
            icon,
            size: 23,
            color: !enabled
                ? Theme.of(context).disabledColor
                : foregroundColor ??
                      (active
                          ? Theme.of(context).colorScheme.onSurface
                          : Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    ),
  );
}

class _DayNightControl extends StatelessWidget {
  final TableController controller;
  const _DayNightControl({required this.controller});
  @override
  Widget build(BuildContext context) {
    final state = controller.session.dayNight;
    return _SharedTableControl(
      controlKey: const ValueKey('shared-day-night'),
      label: 'Day/Night: $state. Tap to change; hold to clear',
      icon: state == 'night'
          ? Icons.dark_mode
          : state == 'day'
          ? Icons.light_mode
          : Icons.brightness_4_outlined,
      active: state != 'neither',
      backgroundColor: switch (state) {
        'day' => const Color(0xFFFFCA62),
        'night' => const Color(0xFF344C91),
        _ => null,
      },
      foregroundColor: switch (state) {
        'day' => const Color(0xFF4A2B05),
        'night' => const Color(0xFFE0E8FF),
        _ => null,
      },
      // Resolve inside the serialized command, so rapid taps do not all
      // capture the same pre-save state. Publication remains durable.
      onTap: () => controller.commit(
        'Cycle day/night',
        mutate: (game) {
          game.dayNight = game.dayNight == 'day' ? 'night' : 'day';
        },
      ),
      onLongPress: () => controller.setDayNight('neither'),
    );
  }
}

/// A whole circular handle attached to the moving left drawer wall.
class _GameHub extends StatelessWidget {
  final TableController controller;
  final bool expanded;
  final bool twoPlayer;
  final VoidCallback onPressed;
  const _GameHub({
    super.key,
    required this.controller,
    required this.expanded,
    required this.onPressed,
    this.twoPlayer = false,
  });
  @override
  Widget build(BuildContext context) => Material(
    shape: CircleBorder(
      side: BorderSide(
        color: Theme.of(context).colorScheme.outline,
        width: 1.5,
      ),
    ),
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    elevation: 4,
    clipBehavior: Clip.antiAlias,
    child: ListenableBuilder(
      listenable: controller,
      builder: (_, _) => Semantics(
        // The web host contains only the two-seat label's invisible DOM text.
        // Its accessible label/value and native 52px action remain unchanged.
        identifier: twoPlayer ? 'two-player-game-menu' : 'game-menu',
        label: 'Game controls',
        value:
            '${expanded ? 'Expanded' : 'Collapsed'}, ${controller.busy ? 'Saving game' : 'Game saved'}',
        button: true,
        expanded: expanded,
        onTap: onPressed,
        excludeSemantics: true,
        child: IconButton(
          onPressed: onPressed,
          icon: const Icon(Icons.tune),
          style: IconButton.styleFrom(
            shape: const CircleBorder(),
            minimumSize: const Size(52, 52),
            maximumSize: const Size(52, 52),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    ),
  );
}

class _EmptyControlSpace extends StatelessWidget {
  final ValueChanged<WorkspacePage> onOpen;
  const _EmptyControlSpace({required this.onOpen});
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.spa_outlined,
              size: 42,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 10),
            const Text(
              'The table',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            const Text('Shared tools for this game'),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () => onOpen(WorkspacePage.dice),
                  icon: const Icon(Icons.casino),
                  label: const Text('Roll dice'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onOpen(WorkspacePage.history),
                  icon: const Icon(Icons.history),
                  label: const Text('History & undo'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onOpen(WorkspacePage.reset),
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset / reload'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Follow the moving inner rail while leaving token widths and retained lane
/// state alone. Horizontal drawers translate (or resize two-player) seats, so
/// their local clip remains the complete rounded rectangle.
class _PlayerSpaceClipper extends CustomClipper<RRect> {
  const _PlayerSpaceClipper({required this.shift, required this.insetLeft});
  final double shift;
  final bool insetLeft;

  @override
  RRect getClip(Size size) {
    final inset = shift.clamp(0.0, size.width);
    return RRect.fromRectAndRadius(
      Rect.fromLTWH(insetLeft ? inset : 0, 0, size.width - inset, size.height),
      const Radius.circular(_playerCornerRadius),
    );
  }

  @override
  bool shouldReclip(_PlayerSpaceClipper old) =>
      shift != old.shift || insetLeft != old.insetLeft;
}

class _PlayerSpace extends StatefulWidget {
  final BoardReorderFeedback reorderFeedback;
  final LifeTapFeedback? sharedLifeFeedback;
  final TableController controller;
  final BoardService board;
  final PlayerState player;
  final int turns, interactionEpoch;
  final bool tokenLeft;
  final double centerNotch;
  final List<Offset> seamControlCenters;
  final bool centerNotchAtStart;
  final bool twoPlayerLayout;
  final double drawerShift;
  final bool drawerOpen;
  final VoidCallback onCloseDrawer;
  final void Function(WorkspacePage, [String?]) onOpen;
  final ValueChanged<bool> onInputLock;
  const _PlayerSpace({
    super.key,
    this.sharedLifeFeedback,
    required this.reorderFeedback,
    required this.controller,
    required this.board,
    required this.player,
    required this.turns,
    required this.tokenLeft,
    required this.centerNotch,
    required this.seamControlCenters,
    required this.centerNotchAtStart,
    required this.twoPlayerLayout,
    required this.drawerShift,
    required this.drawerOpen,
    required this.onCloseDrawer,
    required this.interactionEpoch,
    required this.onOpen,
    required this.onInputLock,
  });
  @override
  State<_PlayerSpace> createState() => _PlayerSpaceState();
}

class _PlayerSpaceState extends State<_PlayerSpace>
    with WidgetsBindingObserver {
  bool compactUtilityReorder = false;
  bool showUtilities = false;
  int localViewEpoch = 0;
  Size? _seatSize;
  bool? _localViews;
  bool _layoutTransitionPending = false;
  final Set<int> _seatPointers = {};
  final Set<SliverReorderableListState> _seatReorders = {};

  void _rememberReorder(BuildContext context) {
    _seatReorders.removeWhere((state) => !state.mounted);
    final state = SliverReorderableList.maybeOf(context);
    if (state != null) _seatReorders.add(state);
  }

  void _cancelSeatPointers() {
    // Pointer cancellation is queued. Reset the list synchronously before a
    // retained lane is reparented, otherwise Flutter can rebuild a dragging
    // item after its old drag geometry has already been unregistered.
    _seatReorders.removeWhere((state) => !state.mounted);
    for (final state in _seatReorders) {
      state.cancelReorder();
    }
    _cancelPointersOnly();
  }

  void _cancelPointersOnly() {
    for (final pointer in _seatPointers.toList()) {
      GestureBinding.instance.cancelPointer(pointer);
    }
    _seatPointers.clear();
  }

  void _settleLayoutTransition() {
    if (_layoutTransitionPending) return;
    _layoutTransitionPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _cancelSeatPointers();
      setState(() {
        compactUtilityReorder = false;
        localViewEpoch++;
      });
      // Let Flutter put the dragged item back from the root overlay before
      // moving the globally retained lane to its new responsive parent.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _layoutTransitionPending = false;
          _seatSize = null;
        });
      });
    });
  }

  final _tokenLaneKey = GlobalKey(debugLabel: 'retained-token-lane');
  final _utilityLaneKey = GlobalKey(debugLabel: 'retained-utility-lane');

  void selectLocalView(bool utilities) {
    if (showUtilities == utilities) return;
    _cancelSeatPointers();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      showUtilities = utilities;
      compactUtilityReorder = false;
      localViewEpoch++;
    });
  }

  late LifeTapFeedback lifeFeedback;
  bool _ownsLifeFeedback = false;

  void _listenToLife() {
    _ownsLifeFeedback = widget.sharedLifeFeedback == null;
    lifeFeedback =
        widget.sharedLifeFeedback ??
        LifeTapFeedback(widget.controller, playerId: widget.player.id);
    lifeFeedback.addListener(_lifeChanged);
  }

  void _lifeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _listenToLife();
    widget.reorderFeedback.addListener(_lifeChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant _PlayerSpace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reorderFeedback != widget.reorderFeedback) {
      oldWidget.reorderFeedback.removeListener(_lifeChanged);
      widget.reorderFeedback.addListener(_lifeChanged);
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.player.id != widget.player.id ||
        oldWidget.sharedLifeFeedback != widget.sharedLifeFeedback) {
      lifeFeedback.removeListener(_lifeChanged);
      if (_ownsLifeFeedback) lifeFeedback.dispose();
      _listenToLife();
    }
    if (oldWidget.interactionEpoch != widget.interactionEpoch ||
        oldWidget.player.generation != widget.player.generation ||
        oldWidget.turns != widget.turns) {
      _cancelPointersOnly();
      compactUtilityReorder = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _cancelSeatPointers();
      setState(() {
        compactUtilityReorder = false;
        localViewEpoch++;
      });
    }
  }

  void setUtilityReorder(bool value) {
    if (utilityScroll.hasClients) utilityScroll.jumpTo(0);
    setState(() => compactUtilityReorder = value);
  }

  String? expandedId;
  String? error;
  final tokenScroll = ScrollController(), utilityScroll = ScrollController();
  Future<void> perform(Future<dynamic> Function() action) async {
    try {
      await action();
      if (mounted && error != null) setState(() => error = null);
    } catch (e) {
      if (mounted) {
        setState(() => error = inputErrorMessage(e));
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.reorderFeedback.removeListener(_lifeChanged);
    lifeFeedback.removeListener(_lifeChanged);
    if (_ownsLifeFeedback) lifeFeedback.dispose();
    tokenScroll.dispose();
    utilityScroll.dispose();
    super.dispose();
  }

  void expand(String id) => setState(() {
    expandedId = expandedId == null ? id : null;
  });

  // Flutter lifts reorder proxies into the screen overlay and computes drag
  // positions in screen coordinates. Keep the viewport upright there, and put
  // the seat rotation inside each item so it travels with the lifted proxy.
  Widget _reorderViewport(Widget child) =>
      RotatedBox(quarterTurns: -widget.turns, child: child);

  Widget _reorderItem(Widget child) =>
      RotatedBox(quarterTurns: widget.turns, child: child);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => _seatPointers.add(event.pointer),
    onPointerUp: (event) => _seatPointers.remove(event.pointer),
    onPointerCancel: (event) => _seatPointers.remove(event.pointer),
    child: RotatedBox(
      quarterTurns: widget.turns,
      child: ClipRRect(
        key: ValueKey('${widget.player.id}-space-clip'),
        clipper: _PlayerSpaceClipper(
          shift: widget.drawerShift,
          insetLeft: !widget.tokenLeft,
        ),
        child: LayoutBuilder(
          builder: (context, seat) {
            final localViews = SeatLayoutPolicy.useLocalViews(
              width: seat.maxWidth,
              textScaler: MediaQuery.textScalerOf(context),
            );
            final changed =
                _seatSize != null &&
                (_seatSize != seat.biggest || _localViews != localViews);
            if (changed && _seatPointers.isNotEmpty) {
              _settleLayoutTransition();
            }
            if (_layoutTransitionPending) {
              return _buildSeat(context, _localViews ?? localViews);
            }
            if (changed) {
              localViewEpoch++;
              compactUtilityReorder = false;
            }
            _seatSize = seat.biggest;
            _localViews = localViews;
            return _buildSeat(context, localViews);
          },
        ),
      ),
    ),
  );

  Widget _buildSeat(BuildContext context, bool localViews) {
    final p = widget.player;
    final tokens = widget.reorderFeedback.tokens;
    final profile = widget.controller.profile(p.seatId);
    final seatWidth = _seatSize!.width;
    final splitTokenWidth = (seatWidth - 1) * .6;
    final splitTokenLeft = widget.tokenLeft ? 0.0 : (seatWidth - 1) * .4 + 1;
    final tokenNeedsClearance =
        widget.twoPlayerLayout ||
        (!localViews &&
            widget.seamControlCenters.any(
              (center) =>
                  center.dx + 30 > splitTokenLeft &&
                  center.dx - 30 < splitTokenLeft + splitTokenWidth,
            ));
    Widget tokenLane = KeyedSubtree(
      key: _tokenLaneKey,
      child: Stack(
        key: ValueKey('${p.id}-token-lane'),
        children: [
          Positioned.fill(
            child: tokens.isEmpty
                ? _EmptyLane(
                    icon: Icons.style_outlined,
                    text: 'Your token board',
                    action: 'Add a token',
                    onTap: () => widget.onOpen(WorkspacePage.tokens),
                  )
                : _reorderViewport(
                    DragBoundary(
                      child: ReorderableListView.builder(
                        scrollController: tokenScroll,
                        reverse: widget.turns == 2,
                        // Corner controls overlay the lane. Only trailing scroll
                        // clearance is needed to reach the last card beneath them.
                        padding: widget.turns == 2
                            ? const EdgeInsets.only(top: 88)
                            : const EdgeInsets.only(bottom: 88),
                        buildDefaultDragHandles: false,
                        itemCount: tokens.length,
                        onReorder: (old, next) => perform(
                          () => widget.reorderFeedback.reorderTokens(old, next),
                        ),
                        proxyDecorator: (child, index, animation) =>
                            Material(elevation: 5, child: child),
                        itemBuilder: (context, index) {
                          _rememberReorder(context);
                          final t = tokens[index];
                          return ReorderableDelayedDragStartListener(
                            key: ValueKey(t.id),
                            index: index,
                            enabled: expandedId == null,
                            child: _reorderItem(
                              TabletTokenCard(
                                token: t,
                                interactionEpoch: Object.hash(
                                  widget.interactionEpoch,
                                  localViewEpoch,
                                ),
                                topContentInset:
                                    tokenNeedsClearance && index == 0
                                    ? _TwoPlayerControlsGeometry
                                          .firstTokenContentInset
                                    : 0,
                                player: p,
                                board: widget.board,
                                playerName: profile.name,
                                quarterTurns: widget.turns,
                                expanded: expandedId == t.id,
                                onExpand: () => expand(t.id),
                                onOpenDetailed: (page) =>
                                    widget.onOpen(page, t.id),
                                onInputLock: widget.onInputLock,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: LayoutBuilder(
              builder: (context, controls) {
                // Keep the original app's calculator at the local bottom-left.
                // A single row retains trailing scroll clearance, even in the
                // narrowest six-player view. Only its text contracts, never the
                // direct action targets.
                // During pointer cancellation a former split lane can retain
                // its layout for one frame inside a much narrower seat. Keep
                // real touch sizes and scroll that transient row, not negative
                // constraints or scaled-down targets.
                final availableWidth = math.max(180.0, controls.maxWidth);
                final gap = availableWidth < 260 ? 4.0 : 12.0;
                final sources = widget.board.effectiveSources(p.id);
                final modifierWidth = math.min(
                  TokenModifierButton.previewLabel(sources).isEmpty
                      ? 44.0
                      : 86.0,
                  availableWidth - 124 - gap * 3,
                );
                Widget circle(Widget child) => Material(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  elevation: 3,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  child: child,
                );
                final row = Row(
                  children: [
                    SizedBox(
                      width: modifierWidth,
                      height: 44,
                      child: TokenModifierButton(
                        key: ValueKey('${p.id}-token-modifiers'),
                        playerName: profile.name,
                        sources: sources,
                        extended: modifierWidth >= 86,
                        onPressed: () => widget.onOpen(WorkspacePage.rules),
                      ),
                    ),
                    const Spacer(),
                    SizedBox(width: gap),
                    circle(
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: IconButton(
                          key: ValueKey('${p.id}-board-summary'),
                          onPressed: () =>
                              widget.onOpen(WorkspacePage.tokenSummary),
                          icon: Icon(
                            Icons.style_outlined,
                            size: 20,
                            semanticLabel: '${profile.name}, board summary',
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    SizedBox(width: gap),
                    circle(
                      SizedBox(
                        width: 40,
                        height: 44,
                        child: IconButton(
                          key: ValueKey('${p.id}-start-turn'),
                          onPressed: () =>
                              perform(() => widget.board.startTurn(p.id)),
                          icon: Icon(
                            ManaIcons.untap,
                            size: 20,
                            semanticLabel: '${profile.name}, Start turn',
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    SizedBox(width: gap),
                    SizedBox(
                      width: 40,
                      height: 44,
                      child: FloatingActionButton.small(
                        key: ValueKey('${p.id}-add-token'),
                        heroTag: '${p.id}-add-token',
                        onPressed: () => widget.onOpen(WorkspacePage.tokens),
                        child: Icon(
                          Icons.add,
                          semanticLabel: '${profile.name}, add token',
                        ),
                      ),
                    ),
                  ],
                );
                return controls.maxWidth < 180
                    ? SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(width: availableWidth, child: row),
                      )
                    : row;
              },
            ),
          ),
        ],
      ),
    );
    final visible = widget.reorderFeedback.utilities;
    Widget innerLane = LayoutBuilder(
      builder: (context, lane) {
        // Short player-local seats keep utility padding compact so the taller
        // life chip and tools never require shrinking the utility touch targets.
        final compactUtilities = lane.maxHeight < 420;
        final lifeHeight = localViews
            ? 136.0
            : (lane.maxHeight * .30 + 32).clamp(160.0, 180.0);
        // Keep the life surface fixed even at the existing 480px boundary.
        // Tools and utilities share the remaining viewport instead of shrinking
        // touch targets, adding a menu, or overflowing the seat.
        final shortFooter =
            lane.maxHeight < lifeHeight + (localViews ? 44 : 0) + 44 + 72;
        void reorderUtilities(int old, int next) =>
            perform(() => widget.reorderFeedback.reorderUtilities(old, next));
        Widget utilityItem(BuildContext context, int index) {
          _rememberReorder(context);
          final u = visible[index];
          final row = _UtilityRow(
            compactSpacing: compactUtilities,
            interactionEpoch: Object.hash(
              widget.interactionEpoch,
              localViewEpoch,
              localViews,
              widget.controller.session.generation,
              p.generation,
            ),
            utility: u,
            player: p,
            board: widget.board,
            onRemove: () => perform(() async {
              await widget.board.removeUtility(p.id, u.id);
              if (mounted && expandedId == u.id) {
                setState(() => expandedId = null);
              }
            }),
            onTempt: () =>
                perform(() => RingService(widget.controller).tempt(p.id, u.id)),
            onOpen: () => widget.onOpen(WorkspacePage.utilities, u.id),
            onChange: (delta, id) => perform(
              () =>
                  widget.board.adjustUtility(p.id, u.id, delta, commandId: id),
            ),
            onResetProwess: (id) => perform(
              () => widget.board.resetProwess(p.id, u.id, commandId: id),
            ),
            onToggle: () =>
                perform(() => widget.board.toggleUtility(p.id, u.id)),
            onMana: (mana, delta, id) => perform(
              () => widget.controller.adjustMana(
                p.id,
                mana,
                delta,
                commandId: id,
              ),
            ),
          );
          return ReorderableDelayedDragStartListener(
            key: ValueKey(u.id),
            index: index,
            enabled: !shortFooter && expandedId == null,
            // The short footer's ordinary SliverList stays seat-local; its
            // separate compact reorder viewport supplies its own item rotation.
            child: shortFooter ? row : _reorderItem(row),
          );
        }

        final utilities = visible.isEmpty
            ? LayoutBuilder(
                builder: (context, space) =>
                    shortFooter || space.maxHeight < 130
                    ? Center(
                        child: TextButton(
                          onPressed: () =>
                              widget.onOpen(WorkspacePage.utilities),
                          child: const Text('Choose utilities'),
                        ),
                      )
                    : _EmptyLane(
                        icon: Icons.widgets_outlined,
                        text: 'Tools for your game',
                        action: 'Choose utilities',
                        onTap: () => widget.onOpen(WorkspacePage.utilities),
                      ),
              )
            : _reorderViewport(
                DragBoundary(
                  // A bounded proxy needs a small over-scroll gutter around
                  // the viewport. Otherwise clamping exactly to its edge stops
                  // Flutter's edge auto-scroller before the first/last slot.
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: ReorderableListView.builder(
                      scrollController: utilityScroll,
                      padding: widget.turns == 2
                          ? const EdgeInsets.only(top: 72)
                          : const EdgeInsets.only(bottom: 72),
                      reverse: widget.turns == 2,
                      buildDefaultDragHandles: false,
                      itemCount: visible.length,
                      onReorder: reorderUtilities,
                      proxyDecorator: (child, index, animation) =>
                          Material(elevation: 5, child: child),
                      itemBuilder: utilityItem,
                    ),
                  ),
                ),
              );
        // Native reorder measures the entire utility (mana can be taller than
        // this viewport). A deliberate compact mode keeps native drag/autoscroll
        // bounded without shrinking gameplay controls or replacing the engine.
        final compactReorderList = Row(
          children: [
            SizedBox(
              width: 44,
              child: IconButton(
                key: ValueKey('${p.id}-finish-utility-reorder'),

                onPressed: () => setUtilityReorder(false),
                icon: const Icon(
                  Icons.done,
                  semanticLabel: 'Done reordering utilities',
                ),
              ),
            ),
            Expanded(
              child: _reorderViewport(
                DragBoundary(
                  key: ValueKey('${p.id}-utility-reorder-boundary'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: CustomScrollView(
                      key: ValueKey('${p.id}-compact-utility-reorder'),
                      controller: utilityScroll,
                      reverse: widget.turns == 2,
                      slivers: [
                        SliverReorderableList(
                          itemCount: visible.length,
                          onReorder: reorderUtilities,
                          proxyDecorator: (child, index, animation) => Material(
                            key: ValueKey('${p.id}-utility-reorder-proxy'),
                            elevation: 5,
                            child: child,
                          ),
                          itemBuilder: (context, index) {
                            _rememberReorder(context);
                            final u = visible[index];
                            return ReorderableDelayedDragStartListener(
                              key: ValueKey('compact-reorder-${u.id}'),
                              index: index,
                              enabled: expandedId == null,
                              child: _reorderItem(
                                Semantics(
                                  label: 'Reorder ${u.name}',
                                  excludeSemantics: true,
                                  hint: 'Hold and drag to reorder',
                                  child: SizedBox(
                                    height: 44,
                                    child: Row(
                                      children: [
                                        const Icon(Icons.drag_handle, size: 18),
                                        Expanded(
                                          child: Text(
                                            u.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
        Widget utilityBody() => shortFooter
            ? compactUtilityReorder
                  ? compactReorderList
                  : CustomScrollView(
                      key: ValueKey('${p.id}-life-footer-scroll'),
                      controller: utilityScroll,
                      slivers: [
                        if (visible.length > 1)
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: 44,
                              child: TextButton.icon(
                                key: ValueKey('${p.id}-start-utility-reorder'),
                                onPressed: expandedId == null
                                    ? () => setUtilityReorder(true)
                                    : null,
                                icon: const Icon(Icons.reorder, size: 18),
                                label: const Text(
                                  'Reorder utilities',
                                  maxLines: 2,
                                ),
                              ),
                            ),
                          ),
                        if (visible.isEmpty)
                          SliverToBoxAdapter(child: utilities)
                        else
                          SliverList(
                            delegate: SliverChildBuilderDelegate(
                              utilityItem,
                              childCount: visible.length,
                            ),
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 72)),
                      ],
                    )
            : utilities;
        Widget utilityArea(Widget body) => LayoutBuilder(
          builder: (context, area) => Stack(
            children: [
              // At the shortest seats, even a fully scrolled 44px control
              // would sit underneath the FAB. Reserve its trailing strip there
              // instead of requiring a hidden portion of a stepper to be tapped.
              Positioned.fill(
                right: !compactUtilityReorder && area.maxHeight < 116 ? 72 : 0,
                child: body,
              ),
              // Reorder already owns its compact Done control. Keep the menu
              // from intercepting that target or a dragged utility row.
              if (!compactUtilityReorder)
                Positioned(
                  right: 12,
                  bottom: math.max(0.0, math.min(12.0, area.maxHeight - 48)),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: PlayerToolsFab(
                      key: ValueKey('${p.id}-utility-tools'),
                      playerId: p.id,
                      playerName: profile.name,
                      quarterTurns: widget.turns,
                      interactionEpoch: Object.hash(
                        widget.interactionEpoch,
                        localViewEpoch,
                        p.generation,
                      ),
                      onUtilities: () => widget.onOpen(WorkspacePage.utilities),
                      onCustomize: () => widget.onOpen(WorkspacePage.player),
                    ),
                  ),
                ),
            ],
          ),
        );
        return _LifePanel(
          compact: localViews,
          seamControlCenters: [
            for (final center in widget.seamControlCenters)
              center -
                  Offset(
                    localViews || !widget.tokenLeft
                        ? 0
                        : (lane.maxWidth / .4) * .6 + 1,
                    0,
                  ),
          ],
          compose: (surface) {
            if (localViews) {
              final utilityContent = KeyedSubtree(
                key: _utilityLaneKey,
                child: KeyedSubtree(
                  key: PageStorageKey('${p.id}-utility-scroll-position'),
                  child: Column(
                    children: [
                      Expanded(
                        key: ValueKey('${p.id}-utility-section'),
                        child: utilityArea(utilityBody()),
                      ),
                    ],
                  ),
                ),
              );
              Widget retained(Widget child, bool active) => IgnorePointer(
                ignoring: !active,
                child: ExcludeSemantics(
                  excluding: !active,
                  child: TickerMode(enabled: active, child: child),
                ),
              );
              final localContent = Column(
                key: ValueKey('${p.id}-local-views'),
                children: [
                  surface,
                  _LocalViewTabs(
                    playerId: p.id,
                    playerName: profile.name,
                    utilities: showUtilities,
                    onChanged: selectLocalView,
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: showUtilities ? 1 : 0,
                      children: [
                        retained(tokenLane, !showUtilities),
                        retained(utilityContent, showUtilities),
                      ],
                    ),
                  ),
                ],
              );
              // Save warnings can consume most of a minimum-size seat. Keep
              // the error visible and make the complete life/body reachable,
              // rather than overflowing or shrinking direct touch targets.
              final minimumHeight = lifeHeight + 44 + 56;
              return lane.maxHeight < minimumHeight
                  ? SingleChildScrollView(
                      key: ValueKey('${p.id}-short-local-view-scroll'),
                      child: SizedBox(
                        height: minimumHeight,
                        child: localContent,
                      ),
                    )
                  : localContent;
            }
            final content = Column(
              children: [
                surface,
                Expanded(
                  key: ValueKey('${p.id}-utility-section'),
                  child: KeyedSubtree(
                    // Both bounded footer presentations share one saved scroll
                    // identity as the two-seat viewport changes height.
                    key: _utilityLaneKey,
                    child: KeyedSubtree(
                      key: PageStorageKey('${p.id}-utility-scroll-position'),
                      child: utilityArea(utilityBody()),
                    ),
                  ),
                ),
              ],
            );
            // During a two-seat opening (especially with a save warning),
            // retain the full life target and reachable footer rather than
            // squeezing it below its minimum or overflowing the player row.
            return lane.maxHeight < lifeHeight + 44
                ? SingleChildScrollView(
                    key: ValueKey('${p.id}-short-life-rail-scroll'),
                    child: SizedBox(height: lifeHeight + 44, child: content),
                  )
                : content;
          },
          height: lifeHeight,
          twoPlayer: widget.twoPlayerLayout,
          hubNotchScale: widget.twoPlayerLayout
              ? 0
              : (1 - widget.drawerShift / 40).clamp(0.0, 1.0),
          centerNotch: widget.centerNotch,
          centerNotchAtStart: widget.centerNotchAtStart,
          player: p,
          profile: profile,
          controller: widget.controller,
          epoch: Object.hash(
            widget.interactionEpoch,
            localViewEpoch,
            localViews,
            p.generation,
            widget.controller.session.generation,
          ),
          onOpen: widget.onOpen,
          lifeFeedback: lifeFeedback,
          onChange: (delta) async {
            await lifeFeedback.adjust(delta);
          },
        );
      },
    );
    return Column(
      children: [
        if (lifeFeedback.error != null || error != null)
          LayoutBuilder(
            builder: (context, warning) => Container(
              color: Theme.of(context).colorScheme.errorContainer,
              width: double.infinity,
              // Only a visible warning needs this internal clearance below
              // the centered two-seat controls. Ordinary cards have no margin.
              padding: EdgeInsets.fromLTRB(
                6,
                widget.twoPlayerLayout ? 32 : 6,
                6,
                6,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      lifeFeedback.error ?? error!,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (lifeFeedback.error != null)
                    Semantics(
                      label: 'Acknowledge life save warning',
                      button: true,
                      onTap: lifeFeedback.clearError,
                      excludeSemantics: true,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: IconButton(
                          key: ValueKey('${p.id}-acknowledge-life-error'),
                          onPressed: lifeFeedback.clearError,
                          icon: const Icon(Icons.close),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              if (localViews) {
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      ignoring: widget.drawerOpen,
                      child: ExcludeSemantics(
                        excluding: widget.drawerOpen,
                        child: Material(
                          color: Theme.of(context).colorScheme.surface,
                          child: innerLane,
                        ),
                      ),
                    ),
                    if (widget.drawerOpen)
                      Semantics(
                        label: 'Close game drawer',
                        button: true,
                        excludeSemantics: true,
                        onTap: widget.onCloseDrawer,
                        child: GestureDetector(
                          key: ValueKey('${p.id}-dismiss-drawer'),
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onCloseDrawer,
                          child: const ColoredBox(color: Colors.transparent),
                        ),
                      ),
                  ],
                );
              }
              final tokenWidth = (box.maxWidth - 1) * .6;
              final railWidth = (box.maxWidth - 1) * .4;
              final railOffset = widget.twoPlayerLayout
                  ? 0.0
                  : (widget.tokenLeft
                        ? -widget.drawerShift
                        : widget.drawerShift);
              final rail = IgnorePointer(
                ignoring: widget.drawerOpen,
                child: ExcludeSemantics(
                  excluding: widget.drawerOpen,
                  child: Material(
                    key: ValueKey('${p.id}-sliding-rail'),
                    color: Theme.of(context).colorScheme.surface,
                    child: innerLane,
                  ),
                ),
              );
              // Rotation maps each seat's outward flank to the same local
              // position. Use the actual player width and lane divider;
              // warnings already move the rail below the shared circles.
              final flankCenter =
                  _TwoPlayerControlsGeometry(
                    Size(box.maxWidth, 0),
                    0,
                  ).dayNight -
                  Offset(tokenWidth + 1, _playerRiverWidth / 2);
              return Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    left: widget.tokenLeft
                        ? tokenWidth + 1 + railOffset
                        : railOffset,
                    top: 0,
                    bottom: 0,
                    width: railWidth,
                    child: widget.twoPlayerLayout
                        ? ClipPath(
                            key: ValueKey('${p.id}-life-clip'),
                            clipper: _TwoPlayerLifeControlClipper(
                              center: flankCenter,
                              enabled:
                                  lifeFeedback.error == null && error == null,
                            ),
                            child: rail,
                          )
                        : rail,
                  ),
                  Positioned(
                    left: widget.tokenLeft ? tokenWidth : railWidth,
                    top: 0,
                    bottom: 0,
                    width: 1,
                    child: ColoredBox(color: Theme.of(context).dividerColor),
                  ),
                  Positioned(
                    left: widget.tokenLeft ? 0 : railWidth + 1,
                    top: 0,
                    bottom: 0,
                    width: tokenWidth,
                    child: Material(
                      color: Theme.of(context).colorScheme.surface,
                      child: ClipRect(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ExcludeSemantics(
                              excluding: widget.drawerOpen,
                              child: IgnorePointer(
                                ignoring: widget.drawerOpen,
                                child: tokenLane,
                              ),
                            ),
                            if (widget.drawerOpen)
                              Positioned(
                                left: 0,
                                top: 0,
                                bottom: 0,
                                // Only the visible token region dismisses
                                // the tray. The board perimeter clips both
                                // paint and taps when a whole seat moves.
                                width: tokenWidth,
                                child: Semantics(
                                  identifier: '${p.id}-dismiss-drawer',
                                  label: 'Close game drawer',
                                  button: true,
                                  excludeSemantics: true,
                                  onTap: widget.onCloseDrawer,
                                  child: GestureDetector(
                                    key: ValueKey('${p.id}-dismiss-drawer'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: widget.onCloseDrawer,
                                    child: const ColoredBox(
                                      color: Colors.transparent,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Each seat owns this selection. Switching never writes game history, and the
/// hidden lane stays mounted with its draft, expansion and scroll position.
class _LocalViewTabs extends StatelessWidget {
  const _LocalViewTabs({
    required this.playerId,
    required this.playerName,
    required this.utilities,
    required this.onChanged,
  });
  final String playerId, playerName;
  final bool utilities;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: ValueKey('$playerId-local-view-tabs'),
    height: 44,
    child: Row(
      children: [
        for (final isUtilities in [false, true])
          Expanded(
            child: Semantics(
              label:
                  '$playerName, ${isUtilities ? 'Utilities' : 'Tokens'} view',
              button: true,
              selected: utilities == isUtilities,
              onTap: () => onChanged(isUtilities),
              excludeSemantics: true,
              child: Material(
                color: utilities == isUtilities
                    ? Theme.of(context).colorScheme.secondaryContainer
                    : Theme.of(context).colorScheme.surfaceContainer,
                child: InkWell(
                  key: ValueKey(
                    '$playerId-${isUtilities ? 'utilities' : 'tokens'}-tab',
                  ),
                  onTap: () => onChanged(isUtilities),
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 3,
                          color: utilities == isUtilities
                              ? Theme.of(context).colorScheme.primary
                              : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Text(
                      isUtilities ? 'Utilities' : 'Tokens',
                      style: TextStyle(
                        color: utilities == isUtilities
                            ? Theme.of(context).colorScheme.onSecondaryContainer
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Control clearance is computed in the actual row's local coordinates, so
/// the two-seat edge of a five-player game and the middle sixth seat agree with
/// the global hub. It clips paint and life hit-testing, not just decoration.
class _SeatSharedControlClipper extends CustomClipper<Path> {
  const _SeatSharedControlClipper(this.centers);
  final List<Offset> centers;
  @override
  Path getClip(Size size) {
    final cutouts = Path();
    for (final center in centers) {
      cutouts.addOval(Rect.fromCircle(center: center, radius: 30));
    }
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      cutouts,
    );
  }

  @override
  bool shouldReclip(_SeatSharedControlClipper old) =>
      centers.length != old.centers.length ||
      List.generate(
        centers.length,
        (i) => centers[i] != old.centers[i],
      ).any((changed) => changed);
}

class _LifePanel extends StatelessWidget {
  final Widget Function(Widget surface) compose;
  final bool twoPlayer;
  final bool phone;
  final Widget? phoneSeatControl;
  final bool compact;
  final double hubNotchScale;
  final double height;
  final double centerNotch;
  final List<Offset> seamControlCenters;
  final bool centerNotchAtStart;
  final PlayerState player;
  final SeatProfile profile;
  final TableController controller;
  final int epoch;
  final Future<void> Function(int) onChange;
  final LifeTapFeedback lifeFeedback;
  final void Function(WorkspacePage, [String?]) onOpen;
  const _LifePanel({
    required this.compose,
    required this.twoPlayer,
    this.phone = false,
    this.phoneSeatControl,
    this.compact = false,
    this.seamControlCenters = const [],
    this.hubNotchScale = 1,
    required this.height,
    required this.centerNotch,
    required this.centerNotchAtStart,
    required this.player,
    required this.profile,
    required this.controller,
    required this.epoch,
    required this.onChange,
    required this.lifeFeedback,
    required this.onOpen,
  });
  @override
  Widget build(BuildContext context) {
    final color = Color(profile.color);
    final artColor = profile.artworkUrl != null ? Colors.white : null;
    final monarch = controller.session.monarchPlayerId == player.id;
    return LayoutBuilder(
      builder: (context, constraints) {
        // One set of rectangles owns both overlay placement and life-ink
        // exclusion, so resizing/rail animation cannot desynchronize them.
        const overlayHeight = 44.0;
        const overlayBottom = 6.0;
        const overlayGap = 4.0;
        final overlayInset = constraints.maxWidth < 132 ? 0.0 : 6.0;
        final ledgerWidth =
            controller.session.players.length >= 5 &&
                constraints.maxWidth >= 156
            ? 120.0
            : constraints.maxWidth < 132
            ? 44.0
            : constraints.maxWidth < 180
            ? 64.0
            : 80.0;
        final hasSummary = _LifeCounterSummary.hasContent(player, controller);
        final summaryWidth = hasSummary
            ? math.min(
                _LifeCounterSummary.preferredWidth(player, controller),
                math.max(
                  0.0,
                  constraints.maxWidth -
                      overlayInset * 2 -
                      ledgerWidth -
                      overlayGap,
                ),
              )
            : 0.0;
        // Center the content that is actually present. An absent summary
        // contributes neither width nor a gap, including zero-valued counters.
        final groupWidth =
            ledgerWidth + (hasSummary ? overlayGap + summaryWidth : 0.0);
        final ledgerRect = Rect.fromLTWH(
          (constraints.maxWidth - groupWidth) / 2,
          height - overlayBottom - overlayHeight,
          ledgerWidth,
          overlayHeight,
        );
        final summaryRect = hasSummary
            ? Rect.fromLTWH(
                ledgerRect.right + overlayGap,
                ledgerRect.top,
                summaryWidth,
                overlayHeight,
              )
            : null;
        final surface = ClipPath(
          key: twoPlayer ? null : ValueKey('${player.id}-life-clip'),
          clipper: seamControlCenters.isNotEmpty
              ? _SeatSharedControlClipper(seamControlCenters)
              : _LifeHubNotch(
                  atStart: centerNotchAtStart,
                  inset: -_playerRiverWidth / 2,
                  enabled: centerNotch > 0,
                  sharedControls: true,
                  twoPlayer: twoPlayer,
                  radiusScale: hubNotchScale,
                ),
          child: _ArtworkSurface(
            key: ValueKey('${player.id}-life-surface'),
            url: profile.artworkUrl,
            artworkFit: BoxFit.cover,
            tint: Color.alphaBlend(
              color.withValues(alpha: .19),
              Theme.of(context).colorScheme.surface,
            ),
            child: Stack(
              children: [
                HalfStepper(
                  label: '${profile.name}, life',
                  value: '${lifeFeedback.life}${monarch ? ', Monarch' : ''}',
                  height: height,
                  inkExclusions: [ledgerRect, ?summaryRect],
                  iconSize: 22,
                  // The signs stay beside the number, not the subdued name.
                  iconY: (compact ? -16 : -10) / height,
                  decreaseKey: ValueKey('${player.id}-life-decrease'),
                  increaseKey: ValueKey('${player.id}-life-increase'),
                  decreaseLabel: '${profile.name}, decrease life by one',
                  increaseLabel: '${profile.name}, increase life by one',
                  onDecrease: () => onChange(-1),
                  onIncrease: () => onChange(1),
                  onDecreaseHoldStep: (amount) => onChange(-amount),
                  onIncreaseHoldStep: onChange,
                  holdStep: 10,
                  interactionEpoch: epoch,
                  foregroundColor: artColor,
                  displayOverlay: Padding(
                    padding: EdgeInsets.only(
                      top: compact
                          ? 44
                          : phone
                          ? (phoneSeatControl == null ? 24 : 42)
                          : 46,
                      bottom: 52,
                    ),
                    child: _LifeDelta(
                      entry:
                          controller.session.history.isNotEmpty &&
                              !controller.session.history.last.undone &&
                              controller.session.history.last.groupKey ==
                                  'life:${player.id}'
                          ? controller.session.history.last
                          : null,
                      builder: (delta) => GestureTotal(
                        playerId: player.id,
                        monarch: monarch,
                        life: lifeFeedback.life,
                        delta: lifeFeedback.displayDelta(delta),
                        color: artColor,
                        fontSize: compact
                            ? 52
                            : phone
                            ? 54
                            : 80,
                      ),
                    ),
                  ),
                ),
                if (phoneSeatControl != null)
                  Positioned(
                    top: 0,
                    left: 42,
                    right: 42,
                    height: 44,
                    child: Center(child: phoneSeatControl!),
                  )
                else
                  Positioned(
                    top: phone ? 6 : 28,
                    // Leave the upper-left of the total free for its crown.
                    left: monarch ? math.max(26, constraints.maxWidth / 2) : 26,
                    right: 26,
                    height: compact ? 16 : 18,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                profile.name,
                                key: ValueKey('${player.id}-player-name'),
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: TextStyle(
                                  color:
                                      (artColor ??
                                              Theme.of(
                                                context,
                                              ).colorScheme.onSurface)
                                          .withValues(
                                            alpha: artColor == null ? .68 : .85,
                                          ),
                                  fontWeight: FontWeight.w500,
                                  fontSize: 12,
                                  height: 1.2,
                                ),
                              ),
                            ),
                            if (player.warnings.isNotEmpty)
                              Icon(
                                Icons.warning_amber_rounded,
                                key: ValueKey('${player.id}-life-warning'),
                                color: const Color(0xFFFFB485),
                                size: 14,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned.fromRect(
                  rect: ledgerRect,
                  child: CommanderLedger(
                    key: ValueKey('${player.id}-commander-ledger'),
                    controller: controller,
                    recipient: player,
                    onOpen: () => onOpen(WorkspacePage.commanderDamage),
                  ),
                ),
                if (summaryRect != null)
                  Positioned.fromRect(
                    rect: summaryRect,
                    child: _LifeCounterSummary(
                      player: player,
                      profile: profile,
                      controller: controller,
                      onOpen: () => onOpen(WorkspacePage.commanderDamage),
                    ),
                  ),
              ],
            ),
          ),
        );
        return compose(surface);
      },
    );
  }
}

/// One stable, accessible target presents active state without adding another
/// toolbar. Every value remains available in the focused Counters route.
class _LifeCounterSummary extends StatelessWidget {
  final PlayerState player;
  final SeatProfile profile;
  final TableController controller;
  final VoidCallback onOpen;
  const _LifeCounterSummary({
    required this.player,
    required this.profile,
    required this.controller,
    required this.onOpen,
  });

  static double preferredWidth(PlayerState player, TableController controller) {
    final count =
        player.counters.values.where((value) => value != 0).length +
        (player.citysBlessing ? 1 : 0) +
        (player.utilities.any(
              (utility) =>
                  {'initiative', 'the_initiative'}.contains(utility.kind) &&
                  utility.isActive,
            )
            ? 1
            : 0);
    return (count * 30.0).clamp(44.0, 180.0);
  }

  static bool hasContent(PlayerState player, TableController controller) =>
      player.citysBlessing ||
      player.counters.values.any((value) => value != 0) ||
      player.utilities.any(
        (utility) =>
            {'initiative', 'the_initiative'}.contains(utility.kind) &&
            utility.isActive,
      );

  @override
  Widget build(BuildContext context) {
    if (!hasContent(player, controller)) return const SizedBox.shrink();
    final initiative = player.utilities.any(
      (utility) =>
          {'initiative', 'the_initiative'}.contains(utility.kind) &&
          utility.isActive,
    );
    final counters = player.counters.entries
        .where((entry) => entry.value != 0)
        .toList();
    final statuses = <Widget>[
      if (player.citysBlessing) const Icon(TableManaIcons.ascend),
      if (initiative) const Icon(Icons.explore_outlined),
    ];
    final entries = <Widget>[
      for (final counter in counters)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (counter.key == 'radiation')
              const BiohazardIcon()
            else
              Icon(switch (counter.key) {
                'energy' => Icons.bolt,
                'poison' => Icons.science_outlined,
                'experience' => Icons.auto_awesome,
                _ => Icons.hexagon_outlined,
              }),
            const SizedBox(width: 2),
            Text(
              '${counter.value}',
              style: const TextStyle(fontSize: 11, height: 1),
            ),
          ],
        ),
    ];
    final summary = [
      if (player.citysBlessing) 'City’s blessing',
      if (initiative) 'Initiative',
      for (final counter in counters) '${counter.key}: ${counter.value}',
    ].join('; ');
    final foreground = profile.artworkUrl == null
        ? Theme.of(context).colorScheme.onSurface
        : Colors.white;
    return Semantics(
      identifier: '${player.id}-life-counter-summary',
      label: '${profile.name}, player counters',
      value: summary,
      hint: 'Open Commander damage and player counters',
      button: true,
      excludeSemantics: true,
      onTap: onOpen,
      child: Material(
        color: profile.artworkUrl == null
            ? Colors.black.withValues(alpha: .13)
            : Colors.black.withValues(alpha: .45),
        borderRadius: BorderRadius.circular(7),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: SizedBox(
            key: ValueKey('${player.id}-life-counter-summary'),
            height: 44,
            child: IconTheme(
              data: IconThemeData(size: 16, color: foreground),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: foreground),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final columns = math.max(
                      1,
                      ((box.maxWidth - 4) / 30).floor(),
                    );
                    final slots = columns * (statuses.isEmpty ? 2 : 1);
                    final shown = entries.length > slots
                        ? [
                            ...entries.take(slots - 1),
                            Text(
                              '+${entries.length - slots + 1}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ]
                        : entries;
                    return Center(
                      child: statuses.isEmpty && entries.isEmpty
                          ? const Icon(Icons.hexagon_outlined, size: 22)
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (statuses.isNotEmpty)
                                  SizedBox(
                                    height: 18,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (final status in statuses)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 2,
                                                  ),
                                              child: status,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                if (statuses.isNotEmpty && shown.isNotEmpty)
                                  const SizedBox(height: 3),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  runSpacing: 3,
                                  children: [
                                    for (final entry in shown)
                                      SizedBox(
                                        width: (box.maxWidth - 4) / columns,
                                        height: 16,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: entry,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Circular clearance follows the hub, rather than removing a full-height strip.
class _LifeHubNotch extends CustomClipper<Path> {
  final bool atStart;
  final double inset;
  final bool enabled;
  final bool sharedControls, twoPlayer;
  final double radiusScale;
  const _LifeHubNotch({
    required this.atStart,
    required this.inset,
    this.enabled = true,
    this.sharedControls = false,
    this.twoPlayer = false,
    this.radiusScale = 1,
  });
  @override
  Path getClip(Size size) => !enabled
      ? (Path()..addRect(Offset.zero & size))
      : Path.combine(
          PathOperation.difference,
          Path()..addRect(Offset.zero & size),
          Path()
            ..addOval(
              Rect.fromCircle(
                center: twoPlayer
                    ? const Offset(26, 26)
                    : Offset(
                        atStart ? inset : size.width - inset,
                        -_playerRiverWidth / 2,
                      ),
                radius: (twoPlayer ? 26 : 30) * radiusScale,
              ),
            )
            ..addOval(
              Rect.fromCircle(
                center: Offset(
                  atStart ? inset + 54 : size.width - inset - 54,
                  -_playerRiverWidth / 2,
                ),
                radius: sharedControls && !twoPlayer ? 26 * radiusScale : 0,
              ),
            ),
        );
  @override
  bool shouldReclip(covariant _LifeHubNotch oldClipper) =>
      atStart != oldClipper.atStart ||
      inset != oldClipper.inset ||
      enabled != oldClipper.enabled ||
      sharedControls != oldClipper.sharedControls ||
      twoPlayer != oldClipper.twoPlayer ||
      radiusScale != oldClipper.radiusScale;
}

class _EmptyLane extends StatelessWidget {
  final IconData icon;
  final String text, action;
  final VoidCallback onTap;
  const _EmptyLane({
    required this.icon,
    required this.text,
    required this.action,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 30,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: onTap,
              child: Text(action, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    ),
  );
}

class _UtilityRow extends StatefulWidget {
  final bool phone;
  final bool compactSpacing;
  final int interactionEpoch;
  final UtilityState utility;
  final PlayerState player;
  final BoardService board;
  final VoidCallback onOpen, onToggle, onTempt;
  final Future<void> Function() onRemove;
  final Future<void> Function(String) onResetProwess;
  final Future<void> Function(int, String) onChange;
  final Future<void> Function(String, int, String) onMana;
  const _UtilityRow({
    this.phone = false,
    this.compactSpacing = false,
    required this.interactionEpoch,
    required this.utility,
    required this.player,
    required this.board,
    required this.onRemove,
    required this.onResetProwess,
    required this.onTempt,
    required this.onOpen,
    required this.onChange,
    required this.onToggle,
    required this.onMana,
  });
  @override
  State<_UtilityRow> createState() => _UtilityRowState();
}

class _UtilityRowState extends State<_UtilityRow> {
  final _previews = ControlPreviews();

  @override
  void dispose() {
    _previews.dispose();
    super.dispose();
  }

  Future<void> _apply(
    String field,
    int Function(int) transform,
    Future<void> Function(String) persist,
  ) async {
    final id = newEntityId();
    setState(
      () => _previews.begin(
        widget.board.controller.session,
        id,
        field,
        transform,
      ),
    );
    final shared = widget.utility.kind == UtilityState.prowessKind
        ? ProwessFeedback.of(widget.board.controller, widget.player)
        : null;
    shared?.begin(
      widget.board.controller.session,
      id,
      ProwessFeedback.field(widget.player, widget.utility),
      transform,
    );
    try {
      await persist(id);
    } finally {
      shared?.finish(id);
      if (mounted) setState(() => _previews.finish(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final utility = widget.utility;
    final board = widget.board;
    final player = widget.player;
    final compactSpacing = widget.compactSpacing;
    final phone = widget.phone;
    final interactionEpoch = widget.interactionEpoch;
    final onRemove = widget.onRemove,
        onTempt = widget.onTempt,
        onOpen = widget.onOpen,
        onToggle = widget.onToggle;
    final field = 'utility:${player.id}:${utility.id}';
    Future<void> onChange(int delta) => _apply(
      field,
      (n) => utility.valueAfterDelta(n, delta),
      (id) => widget.onChange(delta, id),
    );
    Future<void> onMana(String type, int delta) => _apply(
      'mana:${player.id}:$type',
      (n) => math.max(0, n + delta),
      (id) => widget.onMana(type, delta, id),
    );
    int manaValue(String type) => _previews.value(
      board.controller.session,
      'mana:${player.id}:$type',
      player.mana[type] ?? 0,
    );
    final mana = utility.kind == 'mana_pool' || utility.kind == 'mana';
    final minimalTracker =
        utility.kind == UtilityState.prowessKind ||
        utility.kind == UtilityState.speedKind;
    final onArtwork = utility.displayedArtworkUrl != null;
    final step = (utility.configuration['tapIncrement'] as num?)?.toInt() ?? 1;
    final actionOnly = utility.configuration['actionOnly'] == true;
    final hasInlineAction =
        utility.kind == 'the_ring' ||
        UtilityInlineActions.labels.containsKey(utility.kind);
    final toggle =
        utility.configuration['isToggle'] == true ||
        utility.configuration['type'] == 'toggle' ||
        utility.kind == 'citys_blessing' ||
        [
          'monarch',
          'the_monarch',
          'day_night',
          'the_initiative',
          'toggle',
        ].contains(utility.kind);
    final color = utility.displayedArtworkUrl == null
        ? Theme.of(context).colorScheme.onSurface
        : Colors.white;
    return LayoutBuilder(
      builder: (context, constraints) {
        final value = _previews.value(
          board.controller.session,
          field,
          board.utilityValue(player.id, utility.id),
        );
        final speed = utility.kind == UtilityState.speedKind;
        // Keep Speed at a stable right-aligned width, including Max Speed!.
        final largeValue = '$value'.length > 4;
        final narrowStorm =
            (utility.kind == 'storm_count' && constraints.maxWidth < 180) ||
            largeValue;
        final prowess = utility.kind == UtilityState.prowessKind;
        // Prowess has a short fixed title. Keep its reset and stepper on
        // the same line in a mini landscape lane; wrap for text scaling.
        final narrowValue =
            constraints.maxWidth <
            (prowess ? 160 + MediaQuery.textScalerOf(context).scale(50) : 210);
        final stepperWidth = speed ? 126.0 : 90.0;
        final narrowToggle = toggle && constraints.maxWidth < 260;
        final toggleControl = Switch(
          value: board.utilityActive(player.id, utility.id),
          onChanged: (_) => onToggle(),
        );
        final valueStepper = Container(
          key: ValueKey('${utility.id}-value-surface'),
          decoration: BoxDecoration(
            color: utility.displayedArtworkUrl == null
                ? Theme.of(context).colorScheme.surfaceContainerHighest
                : const Color(0xDD111715),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: utility.displayedArtworkUrl == null
                  ? Theme.of(context).colorScheme.outline
                  : const Color(0xFFBDC9C0),
            ),
          ),
          child: HalfStepper(
            label: utility.name,
            value: utility.formatValue(value),
            decreaseLabel: 'Decrease ${utility.name}',
            increaseLabel: 'Increase ${utility.name}',
            onDecrease: speed && value <= UtilityState.speedStart
                ? null
                : () => onChange(-step),
            onIncrease: speed && value >= UtilityState.speedMax
                ? null
                : () => onChange(step),
            onDecreaseHold: utility.legacySingleStepHold
                ? () => onChange(-utility.legacyHoldIncrement)
                : null,
            onIncreaseHold: utility.legacySingleStepHold
                ? () => onChange(utility.legacyHoldIncrement)
                : null,
            holdRepeatInterval: utility.legacySingleStepHold
                ? null
                : const Duration(milliseconds: 300),
            onDecreaseHoldStep: utility.legacySingleStepHold
                ? null
                : (amount) => onChange(-amount),
            onIncreaseHoldStep: utility.legacySingleStepHold
                ? null
                : (amount) => onChange(amount),
            interactionEpoch: interactionEpoch,
            foregroundColor: color,
            iconSize: 15,
            iconPadding: 3,
            displayPadding: 19,
            valueStyle: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        );
        final card = Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          child: _ArtworkSurface(
            url: utility.displayedArtworkUrl,
            // Free the illustration from the heavy full-card scrim once its
            // text has local backing. Action utilities can also expose
            // unplated secondary actions and notices, so retain their scrim.
            artworkShade: UtilityInlineActions.labels.containsKey(utility.kind)
                ? TableArtworkSurface.defaultShade
                : const Color(0x55000000),
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    narrowToggle ? 6 : 10,
                    0,
                    narrowToggle ? 2 : 6,
                    compactSpacing ? 0 : 3,
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: color),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                label: '${utility.name}, details and actions',
                                onTap: onOpen,
                                hint: 'Open utility controls',
                                button: true,
                                excludeSemantics: true,
                                child: InkWell(
                                  key: ValueKey(
                                    'utility-details-${utility.id}',
                                  ),
                                  onTap: onOpen,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 44,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    alignment: AlignmentDirectional.centerStart,
                                    // Keep tracker names visible at every seat size.
                                    child: UtilityArtCaption(
                                      onArtwork: onArtwork,
                                      child: Text(
                                        utility.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (prowess)
                              IconButton.filledTonal(
                                key: ValueKey('utility-reset-${utility.id}'),
                                tooltip: 'Reset prowess',
                                constraints: const BoxConstraints.tightFor(
                                  width: 44,
                                  height: 44,
                                ),
                                iconSize: 20,
                                onPressed: () => _apply(
                                  field,
                                  (_) => 0,
                                  widget.onResetProwess,
                                ),
                                icon: const Icon(Icons.restart_alt),
                              ),
                            if (toggle && !narrowToggle)
                              toggleControl
                            else if (!mana &&
                                !toggle &&
                                !actionOnly &&
                                !hasInlineAction &&
                                !narrowStorm &&
                                !narrowValue)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: SizedBox(
                                  width: stepperWidth,
                                  child: valueStepper,
                                ),
                              ),
                          ],
                        ),
                        if (narrowToggle)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: toggleControl,
                          ),
                        // A portrait Storm row cannot share its value width with
                        // its title while preserving comfortable stepper targets.
                        if (!mana &&
                            !toggle &&
                            !actionOnly &&
                            !hasInlineAction &&
                            (narrowStorm || narrowValue))
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: SizedBox(
                              width: largeValue
                                  ? double.infinity
                                  : stepperWidth,
                              child: valueStepper,
                            ),
                          ),
                        if (mana)
                          LayoutBuilder(
                            builder: (context, constraints) {
                              // Two columns keep both +/- targets usable in the narrow
                              // portrait lane; landscape fits all six colors in two rows.
                              final columns = constraints.maxWidth < 180
                                  ? 1
                                  : constraints.maxWidth >= (phone ? 296 : 200)
                                  ? 3
                                  : 2;
                              final width =
                                  (constraints.maxWidth - (columns - 1) * 4) /
                                  columns;
                              return Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  for (final type in PlayerState.manaColors)
                                    SizedBox(
                                      width: width,
                                      height: 44,
                                      child: Material(
                                        color: _manaColor(type),
                                        borderRadius: BorderRadius.circular(6),
                                        clipBehavior: Clip.antiAlias,
                                        child: HalfStepper(
                                          label: '${_manaName(type)} mana',
                                          value: '${manaValue(type)}',
                                          height: 44,
                                          iconSize: 15,
                                          iconPadding: 5,
                                          displayPadding: 20,
                                          decreaseKey: ValueKey(
                                            '${player.id}-mana-$type-spend',
                                          ),
                                          increaseKey: ValueKey(
                                            '${player.id}-mana-$type-add',
                                          ),
                                          decreaseLabel:
                                              'Spend one ${_manaName(type)} mana',
                                          increaseLabel:
                                              '${_manaName(type)} mana ${manaValue(type)}, add one',
                                          decreaseHint:
                                              'Spend ${_manaName(type)} mana; hold to spend ten',
                                          increaseHint:
                                              'Add ${_manaName(type)} mana; hold to add ten',
                                          onDecrease: () => onMana(type, -1),
                                          onIncrease: () => onMana(type, 1),
                                          onDecreaseHoldStep: (amount) =>
                                              onMana(type, -amount),
                                          onIncreaseHoldStep: (amount) =>
                                              onMana(type, amount),
                                          holdStep: 10,
                                          interactionEpoch: interactionEpoch,
                                          foregroundColor: Colors.white,
                                          valueWidget: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                _manaGlyph(type),
                                                size: 17,
                                                color: Colors.white,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                '${manaValue(type)}',
                                                style: const TextStyle(
                                                  fontSize: 21,
                                                  height: 1,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        if (!minimalTracker &&
                            utility.displayedDescription.isNotEmpty &&
                            utility.kind != 'the_ring')
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: UtilityArtCaption(
                              onArtwork: onArtwork,
                              child: ManaText(
                                utility.displayedDescription,
                                key: ValueKey(
                                  'utility-description-${utility.id}',
                                ),
                                style: TextStyle(fontSize: 12, color: color),
                              ),
                            ),
                          ),
                        if (utility.kind == 'the_ring')
                          RingInline(
                            utility: utility,
                            onTempt: onTempt,
                            trailing: actionOnly
                                ? null
                                : SizedBox(
                                    width: largeValue ? double.infinity : 90,
                                    child: valueStepper,
                                  ),
                          )
                        else
                          UtilityInlineActions(
                            key: ValueKey('inline-actions-${utility.id}'),
                            board: board,
                            playerId: player.id,
                            utility: utility,
                            onOpenDetails: onOpen,
                            valueControl: hasInlineAction && !actionOnly
                                ? SizedBox(
                                    width: largeValue ? double.infinity : 90,
                                    child: valueStepper,
                                  )
                                : null,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        return Semantics(
          label: utility.name,
          onDismiss: () => onRemove(),
          hint:
              'Swipe left to remove utility. Undo is available in game history.',
          child: Dismissible(
            key: ValueKey('swipe-utility-${utility.id}'),
            direction: DismissDirection.endToStart,
            confirmDismiss: (_) async {
              await onRemove();
              // The durable command removes the row. Failed saves leave it
              // intact, matching token swipe behavior and preserving History.
              return false;
            },
            background: Container(
              color: Theme.of(context).colorScheme.errorContainer,
              alignment: AlignmentDirectional.centerEnd,
              padding: const EdgeInsets.all(12),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.delete_outline),
                  SizedBox(width: 6),
                  Text('Remove'),
                ],
              ),
            ),
            child: card,
          ),
        );
      },
    );
  }

  IconData _manaGlyph(String color) => switch (color) {
    'W' => ManaIcons.white,
    'U' => ManaIcons.blue,
    'B' => ManaIcons.black,
    'R' => ManaIcons.red,
    'G' => ManaIcons.green,
    _ => ManaIcons.colorless,
  };
  String _manaName(String color) => switch (color) {
    'W' => 'white',
    'U' => 'blue',
    'B' => 'black',
    'R' => 'red',
    'G' => 'green',
    _ => 'colorless',
  };
  Color _manaColor(String color) => switch (color) {
    'W' => const Color(0xFF6C6149),
    'U' => const Color(0xFF28516B),
    'B' => const Color(0xFF4E405F),
    'R' => const Color(0xFF833D39),
    'G' => const Color(0xFF3E6547),
    _ => const Color(0xFF555D60),
  };
}

/// Immutable uploaded art uses data URIs. Missing remote or imported file art
/// stays selected and falls back visually without mutating saved metadata.
class _ArtworkSurface extends StatelessWidget {
  final String? url;
  final Color? tint;
  final Widget child;
  final BoxFit artworkFit;
  final Color artworkShade;
  const _ArtworkSurface({
    super.key,
    this.url,
    this.tint,
    required this.child,
    this.artworkFit = BoxFit.cover,
    this.artworkShade = TableArtworkSurface.defaultShade,
  });
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: tint ?? Theme.of(context).colorScheme.surfaceContainerLow,
    child: TableArtworkSurface(
      url: url,
      artworkFit: artworkFit,
      artworkShade: artworkShade,
      child: child,
    ),
  );
}

class _LifeDelta extends StatefulWidget {
  final HistoryEntry? entry;
  final Widget Function(int?) builder;
  const _LifeDelta({this.entry, required this.builder});
  @override
  State<_LifeDelta> createState() => _LifeDeltaState();
}

class _LifeDeltaState extends State<_LifeDelta> {
  Timer? expiry;
  int? delta;
  String? version;
  void refresh() {
    final entry = widget.entry;
    final nextVersion = entry == null
        ? null
        : '${entry.id}:${entry.commands.length}';
    if (nextVersion == version) return;
    version = nextVersion;
    expiry?.cancel();
    // A persisted history row is not an active gesture after reopening a game.
    final fresh =
        entry != null &&
        DateTime.now().toUtc().difference(entry.updatedAt) <=
            TableController.groupingWindow;
    delta = fresh ? entry.totalDelta : null;
    if (fresh) {
      expiry = Timer(TableController.groupingWindow, () {
        if (mounted) setState(() => delta = null);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void didUpdateWidget(covariant _LifeDelta oldWidget) {
    super.didUpdateWidget(oldWidget);
    refresh();
  }

  @override
  void dispose() {
    expiry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(delta);
}
