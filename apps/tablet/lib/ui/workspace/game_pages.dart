part of 'table_workspace.dart';

extension _GamePages on _TableWorkspaceState {
  Widget _playerPage() {
    final player = p;
    if (player == null) return _list([const Text('Select a player first.')]);
    final options = _gamePanel('Seat options', [
      _seatColumns([
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Track Summoning Sickness'),
          value: player.summoningSicknessEnabled,
          onChanged: _working
              ? null
              : (value) => _run(
                  () => c.updateState(
                    'Summoning sickness setting',
                    (state) =>
                        state.session
                                .player(player.id)
                                .summoningSicknessEnabled =
                            value,
                    recordHistory: true,
                  ),
                ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: _button(
            'Saved setups',
            () => _go(WorkspacePage.presets),
            icon: Icons.save_outlined,
          ),
        ),
      ], center: true),
    ]);
    return _list(
      [
        ..._playerAppearanceContent(player),
        const SizedBox(height: 10),
        options,
      ],
      controller: _playerScroll,
      controls: false,
    );
  }

  // Use the extra room for a one-line switch label in the options footer.
  // On narrow seats, both sections collapse in reading order.
  Widget _seatColumns(List<Widget> children, {bool center = false}) =>
      LayoutBuilder(
        builder: (context, bounds) {
          if (bounds.maxWidth >=
              458 * MediaQuery.textScalerOf(context).scale(14) / 14) {
            return Row(
              crossAxisAlignment: center
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Expanded(flex: center ? 3 : 1, child: children.first),
                const SizedBox(width: 16),
                Expanded(flex: center ? 2 : 1, child: children.last),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              children.first,
              const SizedBox(height: 8),
              children.last,
            ],
          );
        },
      );

  Widget _tableHubPage() => _list([
    LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 480
            ? 3
            : constraints.maxWidth >= 256
            ? 2
            : 1;
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          key: const ValueKey('drawer-menu-grid'),
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (label, page, icon) in [
              ('Dice', WorkspacePage.dice, Icons.casino_outlined),
              ('History', WorkspacePage.history, Icons.history),
              ('New game', WorkspacePage.reset, Icons.restart_alt),
              ('Archives', WorkspacePage.archives, Icons.archive_outlined),
              (
                'Board wipes',
                WorkspacePage.boardWipes,
                Icons.delete_sweep_outlined,
              ),
              ('Settings', WorkspacePage.settings, Icons.settings_outlined),
            ])
              SizedBox(
                width: width,
                child: OutlinedButton(
                  key: ValueKey('drawer-menu-${page.name}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: Size(width, columns == 1 ? 56 : 92),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _go(page),
                  child: columns == 1
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(icon, size: 22),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(label, textAlign: TextAlign.center),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 26),
                            const SizedBox(height: 8),
                            Text(label, textAlign: TextAlign.center),
                          ],
                        ),
                ),
              ),
          ],
        );
      },
    ),
  ], centered: true);

  double get _playerStatusHeight =>
      max(72.0, MediaQuery.textScalerOf(context).scale(72));

  Widget _playerStatusBadges(PlayerState player) {
    bool monarch() => c.session.monarchPlayerId == player.id;
    bool initiative() => _board.hasInitiative(player.id);
    bool blessing() => c.player(player.id).citysBlessing;
    String field(String key) => 'status:${player.id}:$key';
    bool selected(String key, bool saved) =>
        _projected(field(key), saved ? 1 : 0) == 1;
    Future<void> change(
      String key,
      bool Function() saved,
      Future<dynamic> Function(bool) set, {
      bool clear = false,
    }) {
      final next = !clear && !selected(key, saved());
      return _previewStep(field(key), (_) => next ? 1 : 0, (_) => set(next));
    }

    Widget status(
      String label,
      Widget icon,
      bool active,
      Future<dynamic> Function()? action, {
      Future<dynamic> Function()? clear,
    }) {
      final color = active
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.surfaceContainerHighest;
      return Semantics(
        label: '$label, ${active ? 'On' : 'Off'}',
        button: true,
        enabled: true,
        toggled: active,
        excludeSemantics: true,
        onTap: action,
        onLongPress: clear,
        hint: clear == null ? null : 'Hold to clear $label',
        child: Material(
          color: color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Theme.of(context).colorScheme.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: action,
            onLongPress: clear,
            child: SizedBox(
              height: _playerStatusHeight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconTheme(
                    data: IconThemeData(
                      color: active
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 26,
                    ),
                    child: icon,
                  ),
                  const SizedBox(height: 4),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: LayoutBuilder(
                        builder: (context, bounds) => FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            bounds.maxWidth <
                                    MediaQuery.textScalerOf(context).scale(84)
                                ? label.replaceFirst(' ', '\n')
                                : label,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: active
                                      ? Theme.of(
                                          context,
                                        ).colorScheme.onPrimaryContainer
                                      : Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final badges = <Widget>[
      status(
        'Monarch',
        const MonarchCrown(),
        selected('monarch', monarch()),
        () => change(
          'monarch',
          monarch,
          (on) => c.setMonarch(on ? player.id : null),
        ),
        clear: selected('monarch', monarch())
            ? () => change(
                'monarch',
                monarch,
                (_) => c.setMonarch(null),
                clear: true,
              )
            : null,
      ),
      status(
        'City’s blessing',
        const Icon(TableManaIcons.ascend),
        selected('blessing', blessing()),
        () => change(
          'blessing',
          blessing,
          (on) => c.setCitysBlessing(player.id, on),
        ),
      ),
      status(
        'Initiative',
        const Icon(Icons.explore_outlined),
        selected('initiative', initiative()),
        () => change(
          'initiative',
          initiative,
          (on) => _board.setInitiative(on ? player.id : null),
        ),
        clear: selected('initiative', initiative())
            ? () => change(
                'initiative',
                initiative,
                (_) => _board.setInitiative(null),
                clear: true,
              )
            : null,
      ),
    ];
    final sources = c.session.commanderTrackingSources
        .where((source) => source.ownerPlayerId == player.id)
        .toList();
    final taxes = [for (final source in sources) _inlineTax(player, source)];
    Widget line(List<Widget> items, {int badgeCount = 0}) => Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i != 0) const SizedBox(width: 8),
          Expanded(flex: i < badgeCount ? 3 : 5, child: items[i]),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (_, bounds) {
        final (inline, columns) = _statusLayout(bounds.maxWidth, taxes.length);
        if (inline) {
          return line([...badges, ...taxes], badgeCount: badges.length);
        }
        return Column(
          children: [
            line(badges),
            for (var i = 0; i < taxes.length; i += columns) ...[
              const SizedBox(height: 8),
              line(taxes.skip(i).take(columns).toList()),
            ],
          ],
        );
      },
    );
  }

  // Prefer one continuous row. On narrow seats wrap whole controls rather
  // than compressing the two 44-point tap targets or introducing a popup.
  (bool, int) _statusLayout(double width, int count) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final minBadge = max(55.0, 60 * scale);
    final minTax = max(100.0, 100 * scale);
    final usable = width - 8 * (2 + count);
    final unit = usable / (9 + count * 5);
    return (
      unit * 3 >= minBadge && unit * 5 >= minTax,
      max(1, ((width + 8) / (minTax + 8)).floor()),
    );
  }

  double _statusGroupHeight(double width) {
    final count = c.session.commanderTrackingSources
        .where((s) => s.ownerPlayerId == p?.id)
        .length;
    final (inline, cols) = _statusLayout(width, count);
    return _playerStatusHeight +
        (inline ? 0 : (count / cols).ceil() * (_playerStatusHeight + 8));
  }

  Widget _inlineTax(PlayerState owner, CommanderSource source) {
    final field = 'tax:${owner.id}:${source.id}';
    final sourceName = _commanderSourceLabel(source);
    final role = _focusedCommanderRole(source);
    final disabled = _working || _closing || _navigating || !_validScope;
    Future<void> step(int delta) => _previewStep(
      field,
      (n) => max(0, n + delta),
      (id) => c.adjustCommanderTax(
        owner.id,
        source.id,
        increase: delta > 0,
        commandId: id,
        expectedSessionId: _sessionId,
        expectedGeneration: _sessionGeneration,
      ),
    );
    final colors = Theme.of(context).colorScheme;
    return _fieldPreview(field, () {
      final value = _projected(field, source.tax);
      return Material(
        color: colors.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: _playerStatusHeight,
          child: HalfStepper(
            key: ValueKey('commander-tax-${source.id}'),
            label: '$sourceName tax',
            value: '+$value',
            decreaseLabel: 'Decrease $sourceName tax by 2',
            increaseLabel: 'Increase $sourceName tax by 2',
            onDecrease: disabled || value == 0 ? null : () => step(-2),
            onIncrease: disabled ? null : () => step(2),
            height: _playerStatusHeight,
            iconY: .45,
            displayOverlay: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.balance, size: 15),
                        const SizedBox(width: 4),
                        Text(
                          '$role tax',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '+$value',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _gamePanel(String title, List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );

  Widget _gameGrid(List<Widget> children, {bool settings = false}) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final columns =
              settings && _embedded && constraints.maxWidth >= 670 * scale
              ? 3
              : constraints.maxWidth >= 590 * scale
              ? 2
              : 1;
          final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final child in children)
                SizedBox(width: width, child: child),
            ],
          );
        },
      );

  Widget _gameFieldAction(Widget field, Widget action) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(child: field),
      const SizedBox(width: 8),
      action,
    ],
  );

  List<Widget> _playerAppearanceContent(PlayerState player) {
    final profile = c.profile(player.seatId);
    return [
      _seatColumns([
        _gamePanel('Name & color', [
          _input(
            'profile.name',
            'Player name',
            initial: profile.name,
            live: true,
            onCommitWithOriginal: (value, original) async {
              final name = value.trim();
              if (name.isEmpty) {
                throw const FormatException('Enter a player name.');
              }
              return c.updateState('Rename seat', (state) {
                final target = state.profiles.firstWhere(
                  (s) => s.id == player.seatId,
                );
                if (target.name != original.trim() && target.name != name) {
                  throw StateError(
                    'This name changed in another view. Edit your retained draft to confirm it before saving.',
                  );
                }
                target.name = name;
              });
            },
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 216),
            child: Wrap(
              spacing: 4,
              runSpacing: 0,
              children: [
                for (final color in [
                  0xffd7bd78,
                  0xff83b7ce,
                  0xffb498ca,
                  0xff92bc91,
                  0xffd28f80,
                  0xffb2b5c1,
                  0xffe6ba89,
                  0xff8bc8bf,
                ])
                  Semantics(
                    label: 'Seat color ${color.toRadixString(16)}',
                    button: true,
                    selected: profile.color == color,
                    child: InkWell(
                      onTap: () => _run(
                        () => c.updateState(
                          'Change seat color',
                          (state) =>
                              state.profiles
                                      .firstWhere((s) => s.id == player.seatId)
                                      .color =
                                  color,
                        ),
                      ),
                      child: Container(
                        width: 48,
                        height: 48,
                        padding: const EdgeInsets.all(5),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(color),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: profile.color == color
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 12),
          _playerPartnerToggle(player),
        ]),
        _gamePanel('Life artwork', [
          Semantics(
            image: true,
            label: profile.artworkUrl == null
                ? 'Default seat color'
                : 'Current life artwork',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: double.infinity,
                height: 116,
                child: ColoredBox(
                  color: Color(profile.color),
                  child: TableArtwork(
                    url: profile.artworkUrl,
                    crop: true,
                    showLoadStatus: true,
                    placeholder: Center(
                      child: Icon(
                        profile.artworkUrl == null
                            ? Icons.palette_outlined
                            : Icons.image_outlined,
                        color: Color(profile.color).computeLuminance() > .179
                            ? Colors.black
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            profile.artworkUrl == null ? 'Using seat color' : 'Current artwork',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _button(
                'Search token art',
                () => _run(() async {
                  final art = await showLifeArtworkPicker(
                    context,
                    catalog: catalog,
                    seatName: profile.name,
                    quarterTurns: widget.quarterTurns,
                    current: profile.artworkUrl,
                    queryController: _field('life-art.query'),
                    initialCandidate: _field('life-art.candidate').text.isEmpty
                        ? null
                        : _field('life-art.candidate').text,
                    onCandidateChanged: (value) =>
                        _field('life-art.candidate').text = value ?? '',
                  );
                  if (!mounted || !_validScope) return null;
                  if (art != null) {
                    return c.updateState(
                      'Change seat artwork',
                      (state) =>
                          state.profiles
                                  .firstWhere((s) => s.id == player.seatId)
                                  .artworkUrl =
                              art,
                    );
                  }
                }),
                icon: Icons.image_outlined,
              ),
              if (profile.artworkUrl != null)
                _button(
                  'Remove life artwork',
                  () => _run(
                    () => c.updateState(
                      'Remove seat artwork',
                      (state) =>
                          state.profiles
                                  .firstWhere((s) => s.id == player.seatId)
                                  .artworkUrl =
                              null,
                    ),
                  ),
                  icon: Icons.hide_image_outlined,
                ),
            ],
          ),
        ]),
      ]),
    ];
  }

  Widget _playerPartnerToggle(PlayerState player) => _PartnerToggle(
    enabled: c.session.hasPartner(player.id),
    busy: _working || _closing || _navigating,
    blockReason: () => c.partnerToggleBlockReason(player.id),
    onChange: (value, showGuidance) => _run(() async {
      String? blocked;
      final saved = await c.setHasPartner(
        player.id,
        value,
        onBlocked: (reason) {
          blocked = reason;
          showGuidance(reason);
        },
      );
      // Only the typed, expected guard is local. Storage/scope failures still
      // return false to the existing workspace/global error handling.
      return blocked == null ? saved : null;
    }),
  );

  String _nameForPlayer(String id) {
    for (final player in c.session.players) {
      if (player.id == id) return c.profile(player.seatId).name;
    }
    return 'Previous player';
  }

  // Project supported zero counters into the editor without changing persisted
  // maps on open. Retain every legacy/custom key, including saved zero values.
  Map<String, int> _editablePlayerCounters(PlayerState player) => {
    'energy': 0,
    'poison': 0,
    'experience': 0,
    'radiation': 0,
    ...player.counters,
  };

  int _counterColumns(double width) {
    final wideValues =
        p != null &&
        _editablePlayerCounters(p!).values.any((value) => '$value'.length > 6);
    if (wideValues) return width >= 488 ? 2 : 1;
    return width >= 584 ? 4 : (width >= 288 ? 2 : 1);
  }

  double get _playerCounterHeight =>
      max(64.0, MediaQuery.textScalerOf(context).scale(58));

  String _counterLabel(String key) =>
      key.isEmpty ? 'Counter' : '${key[0].toUpperCase()}${key.substring(1)}';

  String _counterActionLabel(String key) =>
      key.isEmpty ? 'unnamed counter' : key;

  List<Widget> _counterContent(PlayerState player) {
    final counters = _editablePlayerCounters(player);
    final disabled = _working || _closing || _navigating || !_validScope;
    return [
      Semantics(
        identifier: 'player-status-chips',
        container: true,
        explicitChildNodes: true,
        child: _playerStatusBadges(player),
      ),
      const SizedBox(height: 8),
      Semantics(
        identifier: 'player-counter-chips',
        label: 'Player counters',
        container: true,
        explicitChildNodes: true,
        child: _counterGrid([
          for (final entry in counters.entries)
            _fieldPreview('counter:${player.id}:${entry.key}', () {
              final counter = MapEntry(
                entry.key,
                _projected('counter:${player.id}:${entry.key}', entry.value),
              );
              return Semantics(
                key: ValueKey('player-counter-${counter.key}'),
                identifier: 'player-counter-${counter.key}',
                container: true,
                explicitChildNodes: true,
                child: Material(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      Expanded(
                        child: HalfStepper(
                          height: _playerCounterHeight,
                          label: _counterActionLabel(counter.key),
                          value: '${counter.value}',
                          displayPadding: 22,
                          iconPadding: 5,
                          iconSize: 17,
                          displayOverlay: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 22,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (counter.key == 'radiation')
                                        const BiohazardIcon(size: 18)
                                      else
                                        Icon(switch (counter.key) {
                                          'energy' => Icons.bolt,
                                          'poison' => Icons.science_outlined,
                                          'experience' => Icons.auto_awesome,
                                          _ => Icons.hexagon_outlined,
                                        }, size: 18),
                                      const SizedBox(width: 3),
                                      Text(
                                        '${counter.value}',
                                        key: ValueKey(
                                          'player-counter-value-${counter.key}',
                                        ),
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleLarge,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                child: Text(
                                  _counterLabel(counter.key),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                            ],
                          ),
                          decreaseLabel:
                              'Decrease ${_counterActionLabel(counter.key)}',
                          increaseLabel:
                              'Increase ${_counterActionLabel(counter.key)}',
                          onDecrease: disabled || counter.value == 0
                              ? null
                              : () => _stepPlayerCounter(
                                  player.id,
                                  counter.key,
                                  -1,
                                ),
                          onIncrease: disabled
                              ? null
                              : () => _stepPlayerCounter(
                                  player.id,
                                  counter.key,
                                  1,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ]),
      ),
    ];
  }

  Widget _counterGrid(List<Widget> children) => LayoutBuilder(
    builder: (context, bounds) {
      final columns = _counterColumns(bounds.maxWidth);
      final width = (bounds.maxWidth - (columns - 1) * 8) / columns;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var start = 0; start < children.length; start += columns) ...[
            if (start > 0) const SizedBox(height: 8),
            Row(
              children: [
                for (
                  var index = start;
                  index < min(start + columns, children.length);
                  index++
                ) ...[
                  if (index > start) const SizedBox(width: 8),
                  SizedBox(width: width, child: children[index]),
                ],
              ],
            ),
          ],
        ],
      );
    },
  );

  String _commanderSourceLabel(CommanderSource source) {
    final siblings = c.session.commanderTrackingSources
        .where((s) => s.ownerPlayerId == source.ownerPlayerId)
        .toList();
    return '${source.name}${siblings.length > 1 ? ' #${siblings.indexWhere((s) => s.id == source.id) + 1}' : ''}';
  }

  Widget _historyPage() {
    final entries = c.session.history.reversed.toList();
    if (entries.isEmpty) {
      return _list([
        const Icon(Icons.history, size: 40),
        const SizedBox(height: 12),
        const Text(
          'This game has no actions yet.',
          textAlign: TextAlign.center,
        ),
      ], centered: true);
    }
    final players = c.session.players;
    final names = {
      for (final player in players) player.id: c.profile(player.seatId).name,
    };
    final nameCounts = <String, int>{};
    for (final name in names.values) {
      final key = name.trim().toLowerCase();
      nameCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
    }
    final phoneNames = {
      for (final player in players)
        player.id: nameCounts[names[player.id]!.trim().toLowerCase()]! > 1
            ? '${names[player.id]} · Seat ${c.session.seatNumber(player)}'
            : names[player.id]!,
    };
    String affectedNames(HistoryEntry entry) => entry.affectedPlayerIds
        .map(
          (id) =>
              (_phonePresentation ? phoneNames : names)[id] ??
              'Previous player',
        )
        .join(', ');
    final canUndo = c.canUndo;
    final undoEntry = canUndo
        ? c.session.history.lastWhere((entry) => !entry.undone)
        : null;
    final undoLabel = undoEntry == null
        ? ''
        : 'Undo latest: ${undoEntry.summary}';
    Widget row(BuildContext context, int index) {
      if (canUndo && index == 0) {
        final target = undoEntry!.affectedPlayerIds.isEmpty
            ? 'Whole game'
            : 'Affects ${affectedNames(undoEntry)}';
        void undo() => _run(() => c.undo());
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _phonePresentation
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(child: Text(target)),
                    const SizedBox(height: 4),
                    Semantics(
                      label: '$undoLabel. $target',
                      button: true,
                      enabled: !_working,
                      onTap: _working ? null : undo,
                      excludeSemantics: true,
                      child: _button(
                        undoLabel,
                        undo,
                        icon: Icons.undo,
                        primary: true,
                      ),
                    ),
                  ],
                )
              : _button(
                  undoLabel,
                  () => _run(() => c.undo()),
                  icon: Icons.undo,
                  primary: true,
                  compactLabel: 'Undo latest',
                ),
        );
      }
      final entry = entries[index - (canUndo ? 1 : 0)];
      final scheme = Theme.of(context).colorScheme;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: scheme.outline)),
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.undone ? 'Undone · ' : ''}${entry.summary}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: entry.undone ? scheme.onSurfaceVariant : null,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${entry.playerLabel ?? 'Table'} · ${_date(entry.updatedAt)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (entry.affectedPlayerIds.isNotEmpty)
                  Text(
                    'Affected: ${affectedNames(entry)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (entry.tokenSummary.isNotEmpty &&
                    entry.tokenSummary != entry.summary)
                  Text(
                    entry.tokenSummary,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (entry.undoNote != null)
                  Text(
                    entry.undoNote!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final count = entries.length + (canUndo ? 1 : 0);
    return _embedded
        ? _drawerList(itemCount: count, itemBuilder: row)
        : _list([
            for (var index = 0; index < count; index++) row(context, index),
          ]);
  }

  String _date(DateTime date) {
    final d = date.toLocal();
    return '${d.month}/${d.day}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Widget _archivesPage() {
    final archives = c.state.archives.reversed.toList();
    if (archives.isEmpty) {
      return _list([
        const Icon(Icons.archive_outlined, size: 40),
        const SizedBox(height: 12),
        const Text('No archived games yet.', textAlign: TextAlign.center),
      ], centered: true);
    }
    Widget row(BuildContext context, int index) {
      final archive = archives[index];
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _confirm(
              'Restore ${archive.label}?',
              'Archive the current game, then restore this saved board, life, damage, rules and timeline. Saved setups and player appearances stay unchanged.',
              () => c.restoreArchive(archive.id),
              button: 'Save current & restore',
              compactButton: 'Restore',
              closeOnSuccess: true,
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          archive.label,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.restore, size: 20),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _date(archive.savedAt),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    '${archive.session.players.length} players · ${archive.session.history.length} history entries',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return _embedded
        ? _drawerList(itemCount: archives.length, itemBuilder: row)
        : _list([for (var i = 0; i < archives.length; i++) row(context, i)]);
  }

  Widget _stackSection(List<Widget> children) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );

  Widget _boardWipesPage() => _list([
    _gameGrid([
      _stackSection([
        Row(
          children: [
            const Icon(Icons.groups_outlined),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Everyone',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text('Select token types.'),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, bounds) {
            const gap = 10.0;
            final columns = bounds.maxWidth >= (_phonePresentation ? 232 : 280)
                ? 2
                : 1;
            final width = (bounds.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              key: const ValueKey('wipe-scope-everyone'),
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final entry in BoardService.wipeOptions.entries)
                  SizedBox(width: width, child: _wipeOptionButton(entry)),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Text(
          'Match any selected type. All tokens also includes lands and emblems.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ]),
      _stackSection([
        const Text('Choose board wipe action:'),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('wipe-zero'),
          style: _phonePresentation
              ? OutlinedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                )
              : null,
          onPressed: _working || _wipeSelections.isEmpty
              ? null
              : () => _applySelectedWipe(remove: false),
          icon: const Icon(Icons.exposure_zero),
          label: const Text('Set to 0'),
        ),
        const SizedBox(height: 4),
        const Text('Keep the empty stacks, artwork and counters.'),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('wipe-remove'),
          style: _phonePresentation ? _phoneDeleteWipeStyle() : null,
          onPressed: _working || _wipeSelections.isEmpty
              ? null
              : () => _applySelectedWipe(remove: true),
          icon: const Icon(Icons.delete_outline),
          label: Text(
            _wipeSelections.contains('wipe_all')
                ? 'Delete All'
                : 'Delete selected',
          ),
        ),
        const SizedBox(height: 4),
        const Text('Remove the selected token stacks from the board entirely.'),
      ]),
    ]),
    const SizedBox(height: 12),
    Text(
      'Life, player counters and utilities stay. Check protection and other effects first. Undo in History.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  ], centered: true);

  ButtonStyle _phoneDeleteWipeStyle() {
    final error = Theme.of(context).colorScheme.error;
    return FilledButton.styleFrom(
      backgroundColor: Colors.transparent,
      foregroundColor: error,
    ).copyWith(
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? null
            : BorderSide(color: error),
      ),
    );
  }

  Widget _wipeOptionButton(MapEntry<String, String> entry) {
    final selected = _wipeSelections.contains(entry.key);
    void toggle() => _update(() {
      if (entry.key == 'wipe_all') {
        _wipeSelections.clear();
        if (!selected) _wipeSelections.addAll(BoardService.wipeOptions.keys);
      } else {
        _wipeSelections.remove('wipe_all');
        if (selected) {
          _wipeSelections.remove(entry.key);
        } else {
          _wipeSelections.add(entry.key);
        }
      }
    });
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Everyone, ${entry.value}',
      button: true,
      selected: selected,
      enabled: !_working,
      onTap: _working ? null : toggle,
      excludeSemantics: true,
      child: OutlinedButton.icon(
        key: ValueKey('wipe-select-${entry.key}'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 56),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          foregroundColor: selected
              ? scheme.onSecondaryContainer
              : scheme.onSurface,
          backgroundColor: selected ? scheme.secondaryContainer : null,
          side: BorderSide(color: scheme.outline),
        ),
        onPressed: _working ? null : toggle,
        icon: Icon(selected ? Icons.check_box : Icons.check_box_outline_blank),
        label: Text(entry.value, textAlign: TextAlign.center),
      ),
    );
  }

  void _applySelectedWipe({required bool remove}) {
    final selected = Set<String>.of(_wipeSelections);
    final description = selected.contains('wipe_all')
        ? 'all tokens'
        : BoardService.wipeOptions.entries
              .where((entry) => selected.contains(entry.key))
              .map((entry) => entry.value.toLowerCase())
              .join(', ');
    final button = remove
        ? selected.contains('wipe_all')
              ? 'Delete All'
              : 'Delete selected'
        : 'Set to 0';
    _confirm(
      remove
          ? 'Delete $description for everyone?'
          : 'Set $description to 0 for everyone?',
      remove
          ? 'Remove the matching token stacks entirely. Utilities, life and player counters remain. Restore the whole wipe from History.'
          : 'Set matching token amounts to 0 and clear tapped and summoning sickness. Keep the empty stacks, artwork and counters. Utilities, life and player counters remain. Restore the whole wipe from History.',
      () => _board.wipeSelectedEveryone(selected, remove: remove),
      button: button,
      compactButton: button,
      destructive: _phonePresentation && remove,
    );
  }

  Widget _setupChoice(
    String label,
    String visible,
    bool selected,
    VoidCallback action,
  ) => Semantics(
    label: label,
    button: true,
    selected: selected,
    enabled: !_working,
    onTap: _working ? null : action,
    excludeSemantics: true,
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 48),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        backgroundColor: selected
            ? Theme.of(context).colorScheme.secondaryContainer
            : null,
        foregroundColor: selected
            ? Theme.of(context).colorScheme.onSecondaryContainer
            : null,
        side: BorderSide(
          color: selected
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.outline,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: _working ? null : action,
      child: Text(visible, textAlign: TextAlign.center),
    ),
  );

  Widget _emptySeatChoices() {
    const names = ['Bottom left', 'Top left', 'Top right', 'Bottom right'];
    return Column(
      key: const ValueKey('reset-empty-seat'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final slots in [
          [1, 2],
          [0, 3],
        ]) ...[
          if (slots.first == 0) const SizedBox(height: 8),
          Row(
            children: [
              for (final slot in slots) ...[
                if (slot == slots.last) const SizedBox(width: 8),
                Expanded(
                  child: _setupChoice(
                    names[slot],
                    names[slot],
                    _emptySlot == slot,
                    () => _update(() => _emptySlot = slot),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _startingLifeChoices() {
    final lifeField = _field('reset.life', '${c.session.startingLife}');
    final current = int.tryParse(lifeField.text) ?? c.session.startingLife;
    final mode = _field(
      'reset.lifeMode',
      [20, 30, 40].contains(current) ? 'preset' : 'custom',
    );
    final custom = mode.text == 'custom';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Starting life', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          key: const ValueKey('starting-life-choices'),
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final life in [20, 30, 40])
              ChoiceChip(
                label: Text('$life'),
                selected: !custom && current == life,
                onSelected: _working
                    ? null
                    : (_) => _update(() {
                        lifeField.text = '$life';
                        mode.text = 'preset';
                      }),
              ),
            ChoiceChip(
              label: const Text('Custom'),
              selected: custom,
              onSelected: _working
                  ? null
                  : (_) => _update(() {
                      mode.text = 'custom';
                    }),
            ),
          ],
        ),
        if (custom) ...[
          const SizedBox(height: 12),
          _StartingLifeDial(
            value: current,
            enabled: !_working,
            onChanged: (value) => _update(() => lifeField.text = '$value'),
          ),
        ],
      ],
    );
  }

  Widget _resetPage() => _list([
    if (_phonePresentation)
      Padding(
        padding: EdgeInsets.only(bottom: _largerPhoneResetText ? 8 : 12),
        child: const Text('Affects all seats.'),
      ),
    _gameGrid([
      _stackSection([
        Text('Players', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, bounds) {
            // Keep every choice touchable in a narrow game drawer. Wide drawers
            // retain a single row; compact ones wrap rather than shrinking targets.
            final columns = bounds.maxWidth >= 5 * 44 + 4 * 8 ? 5 : 3;
            final width = (bounds.maxWidth - (columns - 1) * 8) / columns;
            return Wrap(
              key: const ValueKey('reset-configuration'),
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final count in [2, 3, 4, 5, 6])
                  SizedBox(
                    width: width,
                    child: _setupChoice(
                      '$count players',
                      '$count',
                      _resetCount == count,
                      () => _update(() => _resetCount = count),
                    ),
                  ),
              ],
            );
          },
        ),
        if (_resetCount == 3) ...[
          const SizedBox(height: 20),
          Text('Empty seat', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          _emptySeatChoices(),
        ],
      ]),
      _startingLifeChoices(),
    ]),
    SizedBox(height: _largerPhoneResetText ? 8 : 20),
    Text(
      _phonePresentation
          ? 'Archives first. Keeps appearances and saved setups.'
          : 'The current game is archived first. Player appearances and saved setups are preserved.',
      textAlign: TextAlign.center,
    ),
    SizedBox(height: _largerPhoneResetText ? 8 : 16),
    _resetActions([
      _button(
        _phonePresentation ? _phoneKeepSetupLabel : 'Keep seats',
        () => _confirm(
          'Keep seats and start a new game?',
          'Archive the current game, then start with $_resetCount players. Keep remaining players’ token entries at zero and utility selections. Clear counters, damage and utility values; restore starting life and disable modifiers and custom rules. Removed seats lose their live boards. Appearances and saved setups remain.',
          () => c.resetGame(
            keepBoard: true,
            playerCount: _resetCount,
            startingLife: _integer('reset.life', min: 1, max: 1000000),
            emptySlot: _emptySlot,
          ),
          button: 'Archive & keep seats',
          compactButton: 'Start game',
          closeOnSuccess: true,
        ),
        icon: Icons.restart_alt,
        compactLabel: 'Keep seats',
      ),
      _button(
        _phonePresentation ? _phoneClearBoardsLabel : 'Reset everything',
        () => _confirm(
          'Reset everything and start a new game?',
          'Archive the current game, then start with $_resetCount players. Clear token lanes, damage, counters and statuses; restore starting life and default Storm and Mana utilities. Disable modifiers and custom rules. Player appearances and saved setups remain.',
          () => c.resetGame(
            keepBoard: false,
            playerCount: _resetCount,
            startingLife: _integer('reset.life', min: 1, max: 1000000),
            emptySlot: _emptySlot,
          ),
          button: 'Archive & reset everything',
          compactButton: 'Start game',
          closeOnSuccess: true,
        ),
        icon: Icons.delete_sweep_outlined,
        compactLabel: 'Reset everything',
      ),
    ]),
  ], centered: true);

  String get _phoneKeepSetupLabel => 'Keep setup';
  String get _phoneClearBoardsLabel => 'Clear boards';

  bool get _largerPhoneResetText =>
      _phonePresentation && MediaQuery.textScalerOf(context).scale(14) > 14;

  Widget _resetActions(List<Widget> actions) => _largerPhoneResetText
      ? _phoneResetActions(actions, [
          _phoneKeepSetupLabel,
          _phoneClearBoardsLabel,
        ])
      : _balancedActions(actions);

  Widget _phoneResetActions(List<Widget> actions, List<String> labels) =>
      LayoutBuilder(
        builder: (context, bounds) {
          const gap = 8.0;
          // Reserve the existing icon, gap and horizontal button padding.
          // Use the active text scaling to switch only when the labels would
          // wrap in their inline slots. No extra row is reserved by default.
          final theme = Theme.of(context);
          final buttonStyle = OutlinedButtonTheme.of(context).style;
          final style =
              buttonStyle?.textStyle?.resolve({}) ?? theme.textTheme.labelLarge;
          final scaler = MediaQuery.textScalerOf(context);
          final scaleFactor = scaler.scale(style?.fontSize ?? 14) / 14;
          final themePadding = buttonStyle?.padding?.resolve({});
          // The default Material 3 icon button's horizontal padding and icon
          // gap compress at larger font scales; keep the icon and tap target.
          final padding =
              themePadding ??
              ButtonStyleButton.scaledPadding(
                const EdgeInsetsDirectional.fromSTEB(16, 0, 24, 0),
                const EdgeInsetsDirectional.fromSTEB(8, 0, 12, 0),
                const EdgeInsetsDirectional.fromSTEB(4, 0, 6, 0),
                scaleFactor,
              );
          final iconGap = 8 - 4 * (scaleFactor.clamp(1, 2) - 1);
          final chromeWidth = padding.horizontal + 18 + iconGap;
          double widthFor(String label) {
            final painter = TextPainter(
              text: TextSpan(text: label, style: style),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout();
            final width = painter.width;
            painter.dispose();
            return width + chromeWidth;
          }

          if (labels.every(
            (label) => widthFor(label) <= (bounds.maxWidth - gap) / 2,
          )) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: actions.first),
                const SizedBox(width: gap),
                Expanded(child: actions.last),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              actions.first,
              const SizedBox(height: gap),
              actions.last,
            ],
          );
        },
      );

  Widget _settingsPage() => _list([
    Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
    const SizedBox(height: 8),
    Semantics(
      label: 'Appearance theme',
      child: Wrap(
        spacing: 8,
        children: [
          for (final theme in ['system', 'light', 'dark'])
            ChoiceChip(
              label: Text(theme[0].toUpperCase() + theme.substring(1)),
              selected: (c.state.settings['theme'] ?? 'dark') == theme,
              onSelected: (_) => _run(
                () => c.updateState(
                  'Change theme',
                  (state) => state.settings['theme'] = theme,
                ),
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    _gameGrid([
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section(
                'Token catalog',
                detail:
                    '${catalog.tokens.length} definitions · database version ${catalog.version}. Updates keep artwork and custom selections.',
              ),
              _button(
                'Check for catalog updates',
                () => _run(() async {
                  final update = await catalog.checkForUpdate();
                  if (!mounted || !_validScope) return;
                  if (update.error != null) throw StateError(update.error!);
                  if (update.version <= catalog.version) {
                    return;
                  }
                  _confirm(
                    'Update token catalog?',
                    'Download database version ${update.version}. The download will be checked before it replaces the current catalog.',
                    () => catalog.applyUpdate(update),
                    button: 'Download & verify',
                  );
                }),
                icon: Icons.download,
                compactLabel: 'Check updates',
              ),
              const SizedBox(height: 10),
              _button(
                'Use bundled catalog',
                () => _confirm(
                  'Restore the bundled catalog?',
                  'Remove the downloaded catalog update. Custom definitions and artwork choices remain.',
                  () => catalog.revertToBundled(),
                ),
                compactLabel: 'Use bundled',
              ),
            ],
          ),
        ),
      ),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section(
                'Player appearance reset',
                detail:
                    'Reset names, colors and life artwork. Your game and setups stay.',
              ),
              _button(
                'Reset saved seat appearance',
                () => _confirm(
                  'Reset all saved player appearances?',
                  'Replace all saved names and colors with defaults and remove life artwork, including hidden seats. This cannot be undone through game history.',
                  () => c.updateState('Reset seat appearances', (state) {
                    const colors = TabletState.seatColors;
                    for (
                      var index = 0;
                      index < state.profiles.length;
                      index++
                    ) {
                      state.profiles[index].name = 'Player ${index + 1}';
                      state.profiles[index].color =
                          colors[index % colors.length];
                      state.profiles[index].artworkUrl = null;
                    }
                  }),
                  button: 'Reset appearances',
                ),
                icon: Icons.person_off_outlined,
                compactLabel: 'Reset appearance',
              ),
            ],
          ),
        ),
      ),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section(
                'Tripling Table',
                detail:
                    'A shared tabletop for Magic tokens, life and utilities. Free to play, with no ads.',
              ),
              const SizedBox(height: 8),
              _button(
                'Support this app',
                () => _go(WorkspacePage.support),
                icon: Icons.favorite_outline,
                compactLabel: 'Support',
              ),
            ],
          ),
        ),
      ),
    ], settings: true),
  ]);
}

/// Expected partner constraints belong beside their toggle, not in global errors.
class _PartnerToggle extends StatefulWidget {
  const _PartnerToggle({
    required this.enabled,
    required this.busy,
    required this.blockReason,
    required this.onChange,
  });
  final bool enabled, busy;
  final String? Function() blockReason;
  final Future<void> Function(bool, ValueChanged<String>) onChange;
  @override
  State<_PartnerToggle> createState() => _PartnerToggleState();
}

class _PartnerToggleState extends State<_PartnerToggle> {
  String? _guidance;
  @override
  void didUpdateWidget(covariant _PartnerToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.blockReason() == null) _guidance = null;
  }

  void _showGuidance(String reason) {
    if (mounted) setState(() => _guidance = reason);
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Has partner'),
    subtitle: _guidance == null
        ? null
        : Text(_guidance!, key: const ValueKey('partner-toggle-guidance')),
    value: widget.enabled,
    onChanged: widget.busy
        ? null
        : (value) async {
            final reason = value ? null : widget.blockReason();
            if (reason != null) {
              _showGuidance(reason);
              return;
            }
            setState(() => _guidance = null);
            await widget.onChange(value, _showGuidance);
          },
  );
}

/// A bounded wheel keeps custom game setup numeric without a keyboard or an
/// always-visible text field. Its value lives in the workspace draft.
class _StartingLifeDial extends StatefulWidget {
  const _StartingLifeDial({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });
  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  State<_StartingLifeDial> createState() => _StartingLifeDialState();
}

class _StartingLifeDialState extends State<_StartingLifeDial> {
  late final FixedExtentScrollController _scroll = FixedExtentScrollController(
    initialItem: widget.value - 1,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final next = (widget.value + delta).clamp(1, 1000000);
    _scroll.jumpToItem(next - 1);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canDecrease = widget.enabled && widget.value > 1;
    final canIncrease = widget.enabled && widget.value < 1000000;
    return Card(
      key: const ValueKey('starting-life-card'),
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Text('Custom starting life', style: theme.textTheme.labelLarge),
            Row(
              children: [
                Semantics(
                  label: 'Decrease starting life',
                  button: true,
                  child: IconButton.filledTonal(
                    style: ButtonStyle(
                      side: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.disabled)
                            ? null
                            : BorderSide(color: colors.outline),
                      ),
                    ),
                    onPressed: canDecrease ? () => _step(-1) : null,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.remove),
                  ),
                ),
                Expanded(
                  child: SizedBox(
                    height: 132,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        IgnorePointer(
                          child: Container(
                            key: const ValueKey('starting-life-selection'),
                            height: 44,
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: colors.primary),
                            ),
                          ),
                        ),
                        // Keep neighboring values readable instead of the
                        // Cupertino wheel's heavily faded default labels.
                        Semantics(
                          label: 'Custom starting life',
                          value: '${widget.value}',
                          increasedValue: canIncrease
                              ? '${widget.value + 1}'
                              : null,
                          decreasedValue: canDecrease
                              ? '${widget.value - 1}'
                              : null,
                          onIncrease: canIncrease ? () => _step(1) : null,
                          onDecrease: canDecrease ? () => _step(-1) : null,
                          excludeSemantics: true,
                          child: ListWheelScrollView.useDelegate(
                            key: const ValueKey('starting-life-dial'),
                            controller: _scroll,
                            physics: widget.enabled
                                ? const FixedExtentScrollPhysics()
                                : const NeverScrollableScrollPhysics(),
                            itemExtent: 44,
                            diameterRatio: 1.5,
                            overAndUnderCenterOpacity: .85,
                            onSelectedItemChanged: (index) {
                              if (widget.enabled) widget.onChanged(index + 1);
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: 1000000,
                              builder: (context, index) => Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '${index + 1}',
                                    style: theme.textTheme.titleLarge!.copyWith(
                                      color: index + 1 == widget.value
                                          ? colors.onPrimaryContainer
                                          : colors.onSurface,
                                      fontWeight: index + 1 == widget.value
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Semantics(
                  label: 'Increase starting life',
                  button: true,
                  child: IconButton.filledTonal(
                    style: ButtonStyle(
                      side: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.disabled)
                            ? null
                            : BorderSide(color: colors.outline),
                      ),
                    ),
                    onPressed: canIncrease ? () => _step(1) : null,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.add),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
