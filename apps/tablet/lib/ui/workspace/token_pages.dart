part of 'table_workspace.dart';

extension _TokenPages on _TableWorkspaceState {
  Widget _tokensPage() {
    if (p == null) {
      return _list([const Text('Open Add tokens from a player’s menu.')]);
    }
    if (_createCustom) return _customTokenPage();
    final selected = _selectedDefinition;
    if (selected != null) {
      if (RingService.isRingDefinition(selected.name, selected.type)) {
        return _list([
          _tokenSearchBack(),
          _section(
            'The Ring',
            detail:
                'Track your Ring progress and choose a Ring-bearer with a utility.',
          ),
          _button(
            'Add The Ring utility',
            () => _run(
              () => _board.addUtility(p!.id, RingService.kind),
              closeOnSuccess: true,
            ),
            primary: true,
          ),
        ]);
      }
      final scope = _board.scope(p!.id);
      final revision = c.session.revision;
      final quantity = _field('create.quantity', '1');
      final create = _button(
        'Create tokens',
        () => _run(
          () => _board.createToken(
            p!.id,
            selected,
            quantity: _integer('create.quantity', min: 1, max: 999999),
            tapped: _createTapped,
            expectedRevision: revision,
            captured: scope,
          ),
          closeOnSuccess: true,
        ),
        icon: Icons.add,
        primary: true,
      );
      if (_phonePresentation) {
        return _phoneTokenCreation(selected, quantity, create);
      }
      return _list([
        _tokenSearchBack(),
        LayoutBuilder(
          builder: (context, bounds) {
            final compact = bounds.maxWidth < 520;
            final artworkWidth = compact ? 140.0 : 180.0;
            final artwork = selected.artwork.firstOrNull;
            final art = artwork == null
                ? null
                : SizedBox(
                    width: artworkWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Full-card JPEGs include opaque white outside the
                        // printed card's rounded corners. Clip the preview,
                        // not its background or cached bytes, so both themes
                        // show through and the complete card stays contained.
                        ClipRRect(
                          key: const ValueKey('creation-card-clip'),
                          borderRadius: BorderRadius.circular(
                            artworkWidth * .06,
                          ),
                          child: AspectRatio(
                            aspectRatio: 5 / 7,
                            child: TableArtwork(
                              key: const ValueKey('creation-token-artwork'),
                              url: artwork.url,
                              fit: BoxFit.contain,
                              showLoadStatus: true,
                              placeholder: const Icon(Icons.image_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TabletArtworkCredit(
                          key: const ValueKey('creation-artwork-credit'),
                          url: artwork.url,
                          artist: artwork.artist,
                        ),
                      ],
                    ),
                  );
            final controls = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _section(
                  selected.name,
                  detail: '${selected.pt} ${selected.cleanType}'.trim(),
                ),
                if (selected.abilities.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: ManaText(selected.abilities),
                  ),
                _tokenQuantityControl(quantity),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Create tapped'),
                  value: _createTapped,
                  onChanged: (v) => _update(() => _createTapped = v),
                ),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: quantity,
                  builder: (context, value, _) {
                    final count = tryWholeNumber(
                      value.text,
                      min: 1,
                      max: 999999,
                    );
                    if (count == null) {
                      // Let a user clear the field to replace the count.
                      // The create action still validates before mutating state.
                      if (value.text.trim().isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Semantics(
                        liveRegion: true,
                        child: Text(
                          'Quantity must be 1–999999.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      );
                    }
                    try {
                      final result = _board.preview(p!.id, selected, count);
                      return _section(
                        'Will create for $_seatName',
                        detail: TokenCreationResult.breakdownString(result),
                      );
                    } catch (e) {
                      return Text(
                        inputErrorMessage(
                          e,
                          fallback:
                              'This quantity cannot be created with the current modifiers.',
                        ),
                      );
                    }
                  },
                ),
                create,
              ],
            );
            if (art == null) return controls;
            return compact
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: art),
                      const SizedBox(height: 12),
                      controls,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      art,
                      const SizedBox(width: 24),
                      Expanded(child: controls),
                    ],
                  );
          },
        ),
      ]);
    }
    final query = _field('tokens.search');
    final search = _workspaceSearchField(
      query: query,
      label: 'Search tokens, abilities, type, or P/T',
      displayLabel: 'Search tokens',
      clearLabel: 'Clear token search',
    );
    if (_phonePresentation) {
      final editing = MediaQuery.viewInsetsOf(context).bottom > 0;
      return _tokenSearchResults(
        query,
        leading: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: _contentTop(
            LayoutBuilder(
              builder: (context, bounds) {
                final textScale =
                    MediaQuery.textScalerOf(context).scale(14) / 14;
                // At exceptional scales preserve a usable entry width and
                // the complete accessible action name, rather than shrinking
                // either tap target or reintroducing the spare toolbar row.
                final labelFits = bounds.maxWidth >= 132 + 115 * textScale;
                return Row(
                  children: [
                    Expanded(child: _phoneTokenSearchField(query)),
                    const SizedBox(width: 6),
                    if (labelFits || textScale <= 1.05)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: (bounds.maxWidth - 100).clamp(48.0, 180.0),
                        ),
                        child: _customTokenAction(phone: true),
                      )
                    else
                      IconButton.outlined(
                        key: const ValueKey('custom-token-action'),
                        tooltip: 'Custom token',
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        onPressed: _working || _navigating || _closing
                            ? null
                            : () => _update(() => _createCustom = true),
                        icon: const Icon(Icons.add),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        phone: true,
        editing: editing,
      );
    }
    return LayoutBuilder(
      builder: (context, bounds) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        const insets = EdgeInsets.fromLTRB(16, 6, 16, 8);
        const actionGap = 12.0;
        // Leave room for a useful field after the corner controls and
        // the labeled action. Set the action on its own line if needed.
        final canShareRow =
            bounds.maxWidth - insets.horizontal - _controlWidth >=
            260 + 150 * textScale + actionGap;
        final chrome = Padding(
          padding: insets,
          child: canShareRow
              ? _contentTop(
                  Row(
                    children: [
                      Expanded(child: search),
                      const SizedBox(width: actionGap),
                      _customTokenAction(),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _contentTop(search),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: _customTokenAction(),
                    ),
                  ],
                ),
        );
        // A native IME or a stacked header in a short split view can leave
        // little vertical space. Keep a stable scrollable parent as the
        // keyboard opens, so the active field and actions stay reachable.
        if (!canShareRow || usesNativePlayerInput(context)) {
          return _tokenSearchResults(query, leading: chrome);
        }
        return Column(
          children: [
            chrome,
            Expanded(child: _tokenSearchResults(query)),
          ],
        );
      },
    );
  }

  Widget _phoneTokenCreation(
    TokenDefinition token,
    TextEditingController quantity,
    Widget create,
  ) {
    final artwork = token.artwork.firstOrNull;
    final seat = p!;
    return LayoutBuilder(
      builder: (context, bounds) {
        // A native keyboard on a short landscape phone can leave little more
        // than the action itself. Keep the scroll body and submit reachable.
        final compactFooter =
            bounds.maxHeight < 265 ||
            MediaQuery.viewInsetsOf(context).bottom > 0;
        // At extreme native IME heights the host's Done remains available;
        // do not make the fixed footer taller than the whole viewport.
        final showFooter = bounds.maxHeight >= 54;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: _list([
                _tokenSearchBack(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (artwork != null) ...[
                      _phoneArtworkThumbnail(token.name, artwork),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: _section(
                        token.name,
                        detail: '${token.pt} ${token.cleanType}'.trim(),
                      ),
                    ),
                  ],
                ),
                _tokenQuantityControl(quantity),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Create tapped'),
                  value: _createTapped,
                  onChanged: (value) => _update(() => _createTapped = value),
                ),
                if (token.abilities.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ManaText(token.abilities),
                  ),
              ]),
            ),
            if (showFooter)
              Material(
                key: const ValueKey('phone-create-footer'),
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    compactFooter ? 2 : 8,
                    16,
                    compactFooter ? 2 : 8,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!compactFooter) ...[
                        Text(
                          'Will create for $_seatIdentity',
                          style: Theme.of(context).textTheme.labelLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: quantity,
                          builder: (context, value, _) {
                            final count = tryWholeNumber(
                              value.text,
                              min: 1,
                              max: 999999,
                            );
                            String? summary;
                            if (count != null) {
                              try {
                                summary = TokenCreationResult.breakdownString(
                                  _board.preview(seat.id, token, count),
                                );
                              } catch (error) {
                                summary = inputErrorMessage(
                                  error,
                                  fallback:
                                      'Cannot create with the current modifiers.',
                                );
                              }
                            } else if (value.text.trim().isNotEmpty) {
                              summary = 'Quantity must be 1–999999.';
                            }
                            return summary == null
                                ? const SizedBox.shrink()
                                : Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      summary,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                          },
                        ),
                      ],
                      create,
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _phoneArtworkThumbnail(String name, ArtworkVariant artwork) =>
      Semantics(
        label: 'View artwork for $name',
        button: true,
        child: Tooltip(
          message: 'View artwork',
          excludeFromSemantics: true,
          child: Material(
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              key: const ValueKey('phone-create-art-thumbnail'),
              focusNode: _phoneArtworkFocus,
              onTap: () => _showPhoneArtwork(name, artwork),
              child: SizedBox(
                width: 58,
                height: 46,
                child: TableArtwork(
                  url: artwork.url,
                  crop: true,
                  fit: BoxFit.cover,
                  placeholder: const Icon(Icons.image_outlined, size: 20),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> _showPhoneArtwork(String name, ArtworkVariant artwork) async {
    _phoneArtworkFocus.requestFocus();
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: Theme.of(context).textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Tooltip(
                        message: 'Close artwork preview',
                        excludeFromSemantics: true,
                        child: MergeSemantics(
                          child: Semantics(
                            label: 'Close artwork preview',
                            child: IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: (bounds.maxHeight - 100)
                        .clamp(48.0, 420.0)
                        .toDouble(),
                    child: AspectRatio(
                      aspectRatio: 5 / 7,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: TableArtwork(
                          key: const ValueKey('creation-token-artwork'),
                          url: artwork.url,
                          fit: BoxFit.contain,
                          showLoadStatus: true,
                          placeholder: const Icon(Icons.image_outlined),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TabletArtworkCredit(
                    key: const ValueKey('creation-artwork-credit'),
                    url: artwork.url,
                    artist: artwork.artist,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted && _phoneArtworkFocus.context != null) {
      _phoneArtworkFocus.requestFocus();
    }
  }

  Widget _phoneTokenSearchField(TextEditingController query) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: query,
        builder: (context, value, _) {
          final hasQuery = value.text.isNotEmpty;
          return Stack(
            alignment: AlignmentDirectional.centerEnd,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: PlayerField(
                  key: const ValueKey('phone-token-search'),
                  controller: query,
                  label: 'Search tokens, abilities, type, or P/T',
                  decoration: InputDecoration(
                    hintText: 'Search tokens',
                    hintMaxLines: 1,
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(
                      8,
                      14,
                      8,
                      14,
                    ),
                    // The active field is usable even when narrow tools occupy
                    // both edges. The clear action retains its own hit area.
                    suffixIcon: hasQuery ? const SizedBox.shrink() : null,
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                  ),
                ),
              ),
              if (hasQuery)
                TextFieldTapRegion(
                  child: MergeSemantics(
                    child: Semantics(
                      label: 'Clear token search',
                      child: Tooltip(
                        message: 'Clear token search',
                        excludeFromSemantics: true,
                        child: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: _working || _navigating || _closing
                              ? null
                              : query.clear,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );

  Widget _phoneTokenTabs() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        for (final (tab, label) in const [
          ('all', 'All'),
          ('recent', 'Recent'),
          ('favorites', 'Favorites'),
          ('custom', 'Custom'),
        ])
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: ChoiceChip(
                label: Text(label),
                padding: EdgeInsets.zero,
                labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                showCheckmark: false,
                selected: _tokenTab == tab,
                onSelected: (_) => _update(() => _tokenTab = tab),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _phoneTokenFilters() {
    final count = _tokenColors.length + (_category == null ? 0 : 1);
    final theme = Theme.of(context);
    Widget label(String text) => Semantics(
      header: true,
      child: Text(text, style: theme.textTheme.labelLarge),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_tokenTab == 'all')
            ExpansionTile(
              key: const PageStorageKey('phone-token-filter-expansion'),
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              leading: const Icon(Icons.filter_list),
              title: Text(
                count == 0
                    ? 'Type & color filters'
                    : 'Type & color filters ($count active)',
              ),
              children: [
                Container(
                  key: const ValueKey('phone-token-filter-panel'),
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label('Type'),
                      Wrap(
                        spacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('All types'),
                            selected: _category == null,
                            onSelected: (_) => _update(() => _category = null),
                          ),
                          for (final category in Category.values.where(
                            (value) =>
                                value != Category.dungeon &&
                                value != Category.counter,
                          ))
                            ChoiceChip(
                              label: Text(category.displayName),
                              selected: _category == category,
                              onSelected: (_) =>
                                  _update(() => _category = category),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      label('Color'),
                      Wrap(
                        spacing: 4,
                        children: [
                          for (final color in const {
                            'W': 'White',
                            'U': 'Blue',
                            'B': 'Black',
                            'R': 'Red',
                            'G': 'Green',
                            'C': 'Colorless',
                          }.entries)
                            Semantics(
                              key: ValueKey('token-color-filter-${color.key}'),
                              label: '${color.value} tokens',
                              button: true,
                              selected: _tokenColors.contains(color.key),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                child: FilterChip(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  labelPadding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  showCheckmark: false,
                                  label: ExcludeSemantics(
                                    child: ManaText(
                                      '{${color.key}}',
                                      style: const TextStyle(fontSize: 24),
                                    ),
                                  ),
                                  selected: _tokenColors.contains(color.key),
                                  onSelected: (selected) => _update(() {
                                    if (color.key == 'C') {
                                      _tokenColors.clear();
                                    } else {
                                      _tokenColors.remove('C');
                                    }
                                    if (selected) {
                                      _tokenColors.add(color.key);
                                    } else {
                                      _tokenColors.remove(color.key);
                                    }
                                  }),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (count > 0)
                        TextButton(
                          onPressed: () => _update(() {
                            _tokenColors.clear();
                            _category = null;
                          }),
                          child: const Text('Clear filters'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _customTokenAction({bool phone = false}) {
    const key = ValueKey('custom-token-action');
    final onPressed = _working || _navigating || _closing
        ? null
        : () => _update(() => _createCustom = true);
    return phone
        ? OutlinedButton(
            key: key,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(44, 48),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            ),
            onPressed: onPressed,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, size: 16),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Custom token',
                    maxLines: 2,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          )
        : OutlinedButton.icon(
            key: key,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(44, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: onPressed,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Custom token', textAlign: TextAlign.center),
          );
  }

  String _phoneTokenEmptyMessage(String query) {
    if (query.trim().isNotEmpty) return 'No tokens match your search.';
    return switch (_tokenTab) {
      'recent' => 'No recent tokens. Tokens you create appear here.',
      'favorites' => 'No favorites yet. Tap a star to save a token.',
      'custom' => 'No custom tokens. Use Custom token to make one.',
      _ when _category != null || _tokenColors.isNotEmpty =>
        'No tokens match these filters.',
      _ => 'No matching tokens. Try another search or create a custom token.',
    };
  }

  Widget _tokenSearchResults(
    TextEditingController query, {
    Widget? leading,
    bool phone = false,
    bool editing = false,
  }) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: query,
    builder: (context, value, _) {
      final tokens = catalog.search(
        value.text,
        tab: _tokenTab,
        category: !phone || _tokenTab == 'all' ? _category : null,
        colors: !phone || _tokenTab == 'all' ? _tokenColors : const {},
      );
      return CustomScrollView(
        key: const PageStorageKey('token-search-results'),
        slivers: [
          if (leading != null) SliverToBoxAdapter(child: leading),
          if (phone) SliverToBoxAdapter(child: _phoneTokenTabs()),
          if (phone && !editing && _tokenTab == 'all')
            SliverToBoxAdapter(child: _phoneTokenFilters()),
          if (!phone) ...[
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final tab in ['all', 'recent', 'favorites', 'custom'])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(
                            '${tab[0].toUpperCase()}${tab.substring(1)}',
                          ),
                          selected: _tokenTab == tab,
                          onSelected: (_) => _update(() => _tokenTab = tab),
                        ),
                      ),
                    const SizedBox(width: 14),
                    ChoiceChip(
                      label: const Text('All types'),
                      selected: _category == null,
                      onSelected: (_) => _update(() => _category = null),
                    ),
                    for (final category in Category.values.where(
                      (category) =>
                          category != Category.dungeon &&
                          category != Category.counter,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ChoiceChip(
                          label: Text(category.displayName),
                          selected: _category == category,
                          onSelected: (_) =>
                              _update(() => _category = category),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final color in const {
                      'W': 'White',
                      'U': 'Blue',
                      'B': 'Black',
                      'R': 'Red',
                      'G': 'Green',
                      'C': 'Colorless',
                    }.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Semantics(
                          key: ValueKey('token-color-filter-${color.key}'),
                          label: '${color.value} tokens',
                          button: true,
                          selected: _tokenColors.contains(color.key),
                          child: FilterChip(
                            showCheckmark: false,
                            label: ExcludeSemantics(
                              child: ManaText(
                                '{${color.key}}',
                                style: const TextStyle(fontSize: 24),
                              ),
                            ),
                            selected: _tokenColors.contains(color.key),
                            onSelected: (selected) => _update(() {
                              if (color.key == 'C') {
                                _tokenColors.clear();
                              } else {
                                _tokenColors.remove('C');
                              }
                              selected
                                  ? _tokenColors.add(color.key)
                                  : _tokenColors.remove(color.key);
                            }),
                          ),
                        ),
                      ),
                    MergeSemantics(
                      child: Semantics(
                        label: 'Clear filters',
                        child: IconButton(
                          icon: const Icon(Icons.filter_alt_off_outlined),
                          onPressed: () => _update(() {
                            _tokenColors.clear();
                            _category = null;
                            query.clear();
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (catalog.error != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(catalog.error!),
              ),
            ),
          if (!catalog.loaded && catalog.error == null)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (tokens.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    phone
                        ? _phoneTokenEmptyMessage(value.text)
                        : 'No matching tokens. Try another search or create a custom token.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              sliver: SliverList.builder(
                itemCount: tokens.length,
                itemBuilder: (context, index) {
                  final token = tokens[index];
                  return _tokenIdentityTile(
                    name: token.name,
                    pt: token.pt,
                    type: token.type,
                    abilities: token.abilities,
                    artwork: token.artwork.firstOrNull?.url,
                    trailing: MergeSemantics(
                      child: Semantics(
                        label: catalog.isFavorite(token.id)
                            ? 'Remove favorite'
                            : 'Favorite token',
                        child: IconButton(
                          icon: Icon(
                            catalog.isFavorite(token.id)
                                ? Icons.star
                                : Icons.star_border,
                          ),
                          onPressed: () =>
                              _run(() => catalog.favorite(token.id)),
                        ),
                      ),
                    ),
                    onTap: () => _selectToken(token),
                  );
                },
              ),
            ),
        ],
      );
    },
  );

  // The catalog and in-play token choosers share one visual identity.
  Widget _tokenIdentityTile({
    Key? key,
    required String name,
    required String pt,
    required String type,
    required String abilities,
    required String? artwork,
    required VoidCallback? onTap,
    Widget? trailing,
    bool selected = false,
    String? note,
  }) => Card(
    child: ListTile(
      key: key,
      selected: selected,
      shape: selected
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
          : null,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
      selectedColor: Theme.of(context).colorScheme.onPrimaryContainer,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 58,
          height: 58,
          child: TableArtwork(
            url: artwork,
            crop: true,
            placeholder: const Icon(Icons.image_outlined),
          ),
        ),
      ),
      title: Text(
        '$name${pt.isEmpty ? '' : ' · $pt'}${note == null ? '' : ' ($note)'}',
      ),
      subtitle: ManaText(
        '${type.replaceAll(RegExp(r'\s+Token$', caseSensitive: false), '')}${abilities.isEmpty ? '' : '\n$abilities'}',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: trailing,
      onTap: onTap,
    ),
  );

  Widget _customTokenPage() => CustomTokenFormValidation(
    name: _field('custom.name'),
    power: _field('custom.power'),
    toughness: _field('custom.toughness'),
    colors: _field('custom.colors'),
    builder: (validation) => _list([
      Row(
        children: [
          Expanded(child: _section('Custom token')),
          _button(
            _phonePresentation ? 'Back' : 'Cancel',
            () => _update(() {
              _createCustom = false;
              _clearCustomTokenDraft();
            }),
            icon: _phonePresentation ? Icons.arrow_back : Icons.close,
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _gameGrid([
            validation.field('name', _input('custom.name', 'Name')),
            validation.field(
              'colors',
              CustomTokenColorPicker(
                controller: _field('custom.colors'),
                enabled: !_working,
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (_field('custom.artwork').text.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _art(
                    _field('custom.artwork').text,
                    width: 88,
                    height: 88,
                  ),
                ),
              ],
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _button(
                      'Choose artwork',
                      () => _run(() async {
                        final image = await _pickArtwork();
                        if (image != null) {
                          _field('custom.artwork').text = image;
                        }
                      }),
                      icon: Icons.add_photo_alternate_outlined,
                    ),
                    if (_field('custom.artwork').text.isNotEmpty)
                      _button(
                        'Remove artwork',
                        () => _update(() => _field('custom.artwork').clear()),
                        icon: Icons.hide_image_outlined,
                      ),
                  ],
                ),
              ),
            ],
          ),
          _input('custom.type', 'Type', initial: 'Creature'),
          _input('custom.abilities', 'Abilities', maxLines: 3),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: validation.field(
                'stats',
                Row(
                  children: [
                    for (final (label, icon) in [
                      ('Power', ManaIcons.power),
                      ('Toughness', ManaIcons.toughness),
                    ]) ...[
                      if (label == 'Toughness')
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text('/'),
                        ),
                      Expanded(
                        child: PlayerField(
                          label: label,
                          controller: _field('custom.${label.toLowerCase()}'),
                          numeric: true,
                          statSymbols: true,
                          prefixIcon: _phonePresentation ? null : Icon(icon),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 10,
        children: [
          _button('Save custom token', () {
            if (!validation.validate()) return;
            _run(() async {
              final name = _field('custom.name').text.trim();
              final colors = _field(
                'custom.colors',
              ).text.trim().toUpperCase().replaceAll(' ', '');
              final power = _field('custom.power').text.trim();
              final toughness = _field('custom.toughness').text.trim();
              final definition = TokenDefinition(
                name: name,
                pt: power.isEmpty ? '' : '$power/$toughness',
                type: _field('custom.type').text.trim(),
                colors: colors,
                abilities: _field('custom.abilities').text.trim(),
                popularity: 0,
                artwork: _field('custom.artwork').text.isEmpty
                    ? const []
                    : [
                        ArtworkVariant(
                          set: 'Custom',
                          url: _field('custom.artwork').text,
                          artist: 'user uploaded',
                        ),
                      ],
              );
              await catalog.saveCustom(definition);
              _clearCustomTokenDraft();
              _selectToken(definition);
              _createCustom = false;
            });
          }, primary: true),
        ],
      ),
    ], controller: validation.scrollController),
  );

  Widget _tokenSearchBack() => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      key: const ValueKey('creation-back-to-search'),
      onPressed: () => _update(() => _selectedDefinition = null),
      icon: const Icon(Icons.arrow_back),
      label: const Text('Back to search'),
    ),
  );

  void _clearCustomTokenDraft() {
    for (final key
        in _fields.keys.where((key) => key.startsWith('custom.')).toList()) {
      _fields[key]!.clear();
    }
    _field('custom.type').text = 'Creature';
  }

  void _selectToken(TokenDefinition definition) => _update(() {
    _selectedDefinition = definition;
    _field('create.quantity', '1').text = '1';
    _createTapped = false;
  });

  /// The middle of the count control is exact entry; the two endpoints are
  /// independent full-height tap targets. Only one current value is displayed.
  Widget _tokenQuantityControl(
    TextEditingController quantity,
  ) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: quantity,
    builder: (context, value, _) {
      final current = tryWholeNumber(value.text, min: 1, max: 999999);
      final amount = current ?? 1;
      void set(int n) => quantity.text = '$n';
      final scheme = Theme.of(context).colorScheme;
      Widget endpoint(bool increase) {
        final label = increase
            ? 'Increase creation quantity'
            : 'Decrease creation quantity';
        final action = _working || (increase ? amount >= 999999 : amount <= 1)
            ? null
            : () => set(
                ((tryWholeNumber(quantity.text, min: 1, max: 999999) ?? 1) +
                        (increase ? 1 : -1))
                    .clamp(1, 999999),
              );
        return Semantics(
          label: label,
          value: value.text,
          button: true,
          enabled: action != null,
          onTap: action,
          child: ExcludeSemantics(
            child: SizedBox(
              width: 48,
              height: 52,
              child: InkWell(
                onTap: action,
                child: Icon(
                  increase ? Icons.add : Icons.remove,
                  color: action == null
                      ? Theme.of(context).disabledColor
                      : scheme.onSurface,
                ),
              ),
            ),
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Quantity', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Ink paints the pill without restricting the rectangular hit targets.
              Ink(
                key: const ValueKey('creation-quantity-control'),
                decoration: ShapeDecoration(
                  color: scheme.surfaceContainerHighest,
                  shape: StadiumBorder(
                    side: BorderSide(color: scheme.outlineVariant),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    endpoint(false),
                    SizedBox(
                      width: 108,
                      child: PlayerField(
                        controller: quantity,
                        label: 'Quantity before modifiers',
                        numeric: true,
                        textAlign: TextAlign.center,
                        textStyle: Theme.of(context).textTheme.titleLarge,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                          suffixIcon: Icon(Icons.dialpad, size: 16),
                          suffixIconConstraints: BoxConstraints.tightFor(
                            width: 24,
                          ),
                        ),
                      ),
                    ),
                    endpoint(true),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (var n = 1; n <= 5; n++)
                    ChoiceChip(
                      label: Text('$n'),
                      selected: n == current,
                      onSelected: _working ? null : (_) => set(n),
                    ),
                ],
              ),
            ],
          ),
        ],
      );
    },
  );

  Widget _creationQuantityShortcuts(TextEditingController quantity) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: quantity,
        builder: (context, value, _) {
          final amount = tryWholeNumber(value.text, min: 1, max: 999999) ?? 1;
          void setAmount(int next) =>
              quantity.text = '${next.clamp(1, 999999)}';
          return Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 156,
                child: HalfStepper(
                  height: 48,
                  label: 'Creation quantity',
                  value: '$amount',
                  decreaseLabel: 'Decrease creation quantity',
                  increaseLabel: 'Increase creation quantity',
                  onDecrease: _working || amount <= 1
                      ? null
                      : () => setAmount(
                          (tryWholeNumber(quantity.text, min: 1, max: 999999) ??
                                  1) -
                              1,
                        ),
                  onIncrease: _working || amount >= 999999
                      ? null
                      : () => setAmount(
                          (tryWholeNumber(quantity.text, min: 1, max: 999999) ??
                                  1) +
                              1,
                        ),
                ),
              ),
              for (var count = 1; count <= 5; count++)
                ChoiceChip(
                  label: Text('$count'),
                  selected: amount == count,
                  onSelected: (_) => setAmount(count),
                ),
            ],
          );
        },
      );

  Widget _tokenPage() {
    final player = p;
    if (player == null) return _list([const Text('Select a player first.')]);
    TokenState? token;
    for (final candidate in player.tokens) {
      if (candidate.id == _itemId) token = candidate;
    }
    if (token == null) {
      return _list([
        const Text('This token is no longer on the board.'),
        _button('Add tokens', () => _go(WorkspacePage.tokens)),
      ]);
    }
    return switch (_page) {
      WorkspacePage.tokenStatus => _tokenStatus(
        _tokenPreviews.value(_board, player.id, token),
      ),
      WorkspacePage.tokenCounters => _tokenCounters(
        _tokenPreviews.value(_board, player.id, token),
      ),
      WorkspacePage.tokenSplit => _tokenSplit(token),
      WorkspacePage.tokenArtwork => _list([
        TabletArtworkSelection(
          board: _board,
          catalog: catalog,
          player: player,
          token: token,
          quarterTurns: widget.quarterTurns,
          phoneControlsWidth: _phonePresentation ? _controlWidth : null,
          draftUrlController: _field('artwork.url'),
          initialCandidate: _field('artwork.candidate').text.isEmpty
              ? null
              : Map<String, dynamic>.from(
                  jsonDecode(_field('artwork.candidate').text) as Map,
                ),
          onCandidateChanged: (value) => _field('artwork.candidate').text =
              value == null ? '' : jsonEncode(value),
        ),
      ], controls: !_phonePresentation),
      _ => _tokenDetails(token),
    };
  }

  Future<void> _previewTokenStep(
    String playerId,
    String tokenId,
    TokenStep step,
    BoardScope scope,
  ) {
    final id = newEntityId();
    return _runDirect(
      () => _board.stepToken(
        playerId,
        tokenId,
        step,
        captured: scope,
        commandId: id,
      ),
      onPreviewBegin: () => _tokenPreviews.begin(id, scope, tokenId, step),
      onPreviewFinish: () => _tokenPreviews.finish(id),
    );
  }

  Widget _numberRow({
    required String id,
    required String label,
    required int value,
    required Future<void> Function(int, int) set,
    required Future<void> Function(int) change,
    int minimum = 0,
    int maximum = 999999,
    int? stepMaximum,
    bool editValue = false,
  }) => Column(
    children: [
      _stepper(
        label,
        value,
        () => change(-1),
        () => change(1),
        minimum: minimum,
        maximum: stepMaximum ?? maximum,
        edit: () => _update(() {
          _editingNumber = id;
          _field(id, '$value').text = '$value';
        }),
        editValue: editValue,
        holdMinusStep: (amount) => change(-amount),
        holdPlusStep: (amount) => change(amount),
      ),
      if (_editingNumber == id)
        Row(
          children: [
            Expanded(
              child: _input(
                id,
                'Set $label',
                initial: '$value',
                numeric: true,
                onCommitWithOriginal: (text, original) => set(
                  _wholeNumber(text, min: minimum, max: maximum),
                  // The conflict baseline is a stored typed integer, not the
                  // new draft. Generated totals can exceed manual-entry bounds.
                  int.parse(original),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _button(
              'Set',
              () => _run(() async {}, after: () => _editingNumber = null),
              icon: Icons.check,
            ),
          ],
        ),
    ],
  );

  Widget _tokenStatus(TokenState t) {
    final player = p!;
    final scope = _board.scope(player.id);
    return _list([
      _section(
        t.name,
        detail:
            'Tap a number to set it. New eligible tokens gain summoning sickness when the total increases.',
      ),
      _numberRow(
        id: '${t.id}.status.amount',
        label: 'Total',
        value: t.amount,
        stepMaximum: BoardService.maxStoredTokenTotal,
        set: (v, original) => _board.editToken(
          player.id,
          t.id,
          amount: v,
          captured: scope,
          expectedFields: {'amount': '$original'},
        ),
        change: (d) => _previewTokenStep(
          player.id,
          t.id,
          TokenStep(TokenStepKind.total, d),
          scope,
        ),
      ),
      if (!t.isEmblem)
        _numberRow(
          id: '${t.id}.status.tapped',
          label: 'Tapped',
          value: t.tapped,
          maximum: t.amount,
          set: (v, original) => _board.editToken(
            player.id,
            t.id,
            tapped: v,
            captured: scope,
            expectedFields: {'tapped': '$original'},
          ),
          change: (d) => _previewTokenStep(
            player.id,
            t.id,
            TokenStep(TokenStepKind.tapped, d),
            scope,
          ),
        ),
      if (t.hasPowerToughness)
        _numberRow(
          id: '${t.id}.status.sick',
          label: 'Summoning sick',
          value: t.summoningSick,
          maximum: t.amount,
          set: (v, original) => _board.editToken(
            player.id,
            t.id,
            summoningSick: v,
            captured: scope,
            expectedFields: {'summoningSick': '$original'},
          ),
          change: (d) => _previewTokenStep(
            player.id,
            t.id,
            TokenStep(TokenStepKind.summoningSick, d),
            scope,
          ),
        ),
    ]);
  }

  Future<void> _backFromPhoneAddCounter({bool keyboardFirst = false}) async {
    if (_working || _closing || _navigating || _selectedCounter == null) {
      return;
    }
    final wasEditing = await PlayerKeyboardHost.finishActiveEntry(
      _phoneAddCounterFormAnchor.currentContext,
    );
    if (!mounted || _working || _closing || _navigating) return;
    if (keyboardFirst && wasEditing) return;
    _update(() => _selectedCounter = null);
  }

  Widget _phoneAddCounterQuantity(String id, TextEditingController quantity) {
    const maximum = 999999;
    const label = 'Counter quantity (applied exactly)';
    _numericInitials[id] = '1';
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: quantity,
      builder: (context, value, _) {
        final number = tryWholeNumber(value.text, min: 1, max: maximum);
        final amount = number ?? 1;
        final scheme = Theme.of(context).colorScheme;
        void set(int next) => quantity.text = '${next.clamp(1, maximum)}';

        Widget endpoint(bool increase) => IconButton(
          key: ValueKey('counter-quantity-${increase ? 'plus' : 'minus'}'),
          tooltip: increase
              ? 'Increase counter quantity'
              : 'Decrease counter quantity',
          constraints: const BoxConstraints.tightFor(width: 44, height: 48),
          onPressed: _working || (increase ? amount == maximum : amount == 1)
              ? null
              : () => set(
                  (tryWholeNumber(quantity.text, min: 1, max: maximum) ?? 1) +
                      (increase ? 1 : -1),
                ),
          icon: Icon(increase ? Icons.add : Icons.remove, size: 20),
        );

        return TextFieldTapRegion(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const ValueKey('counter-exact-quantity-control'),
                decoration: BoxDecoration(
                  border: Border.all(color: scheme.outline),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    endpoint(false),
                    Expanded(
                      child: PlayerField(
                        controller: quantity,
                        label: label,
                        numeric: true,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          hintText: 'Quantity',
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    endpoint(true),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                key: const ValueKey('counter-quantity-presets'),
                children: [
                  for (var count = 1; count <= 5; count++) ...[
                    if (count > 1) const SizedBox(width: 4),
                    Expanded(
                      child: Semantics(
                        selected: number == count,
                        child: OutlinedButton(
                          key: ValueKey('counter-quantity-preset-$count'),
                          onPressed: _working ? null : () => set(count),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            padding: EdgeInsets.zero,
                            backgroundColor: number == count
                                ? scheme.secondaryContainer
                                : null,
                            foregroundColor: number == count
                                ? scheme.onSecondaryContainer
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (number == count) ...[
                                const ExcludeSemantics(
                                  child: Icon(Icons.check, size: 14),
                                ),
                                const SizedBox(width: 3),
                              ],
                              Text('$count'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _tokenCounters(TokenState t) {
    final player = p!;
    final scope = _board.scope(player.id);
    final key = '${t.id}.counters';
    final selected = _selectedCounter;
    if (selected != null) {
      final quantity = _field('$key.quantity', '1');
      return _list([
        _button(
          'Back to counters',
          _phonePresentation
              ? _backFromPhoneAddCounter
              : () => _update(() => _selectedCounter = null),
          icon: Icons.arrow_back,
        ),
        _section('Add $selected', detail: t.name),
        if (_phonePresentation)
          _phoneAddCounterQuantity('$key.quantity', quantity)
        else ...[
          _input(
            '$key.quantity',
            'Counter quantity (applied exactly)',
            initial: '1',
            numeric: true,
          ),
          _creationQuantityShortcuts(quantity),
        ],
        _button(
          _phonePresentation ? 'Add to this stack' : 'Add to All',
          () => _run(
            () => _board.addSelectedCounter(
              player.id,
              t.id,
              selected,
              _integer('$key.quantity', min: 1, max: 999999),
            ),
            after: () => _selectedCounter = null,
          ),
          icon: Icons.add_circle_outline,
          primary: true,
        ),
        if (t.amount > 1) ...[
          const SizedBox(height: 10),
          const Text(
            'Split one untapped token with its existing counters, then add this exact quantity. The remaining stack keeps its status; the new token is not summoning sick.',
          ),
          _button(
            'Split & Add to One',
            () => _run(
              () => _board.splitAndAddCounter(
                player.id,
                t.id,
                selected,
                _integer('$key.quantity', min: 1, max: 999999),
                captured: scope,
              ),
              closeOnSuccess: true,
            ),
            icon: Icons.call_split,
          ),
        ],
      ]);
    }
    final query = _field('$key.search');
    return _list([
      _section(
        t.name,
        detail: 'Tap any counter number to Set an exact value, including zero.',
      ),
      if (_phonePresentation) _section('Current counter values'),
      for (final entry in <String, int>{
        '+1/+1': t.plusOneCounters,
        '-1/-1': t.minusOneCounters,
        ...t.counters,
      }.entries)
        _numberRow(
          id: '$key.set.${entry.key}',
          label: entry.key,
          value: entry.value,
          editValue: _phonePresentation,
          set: (value, original) => _board.setCounter(
            player.id,
            t.id,
            entry.key,
            value,
            captured: scope,
            expectedValue: original,
          ),
          change: (d) => _previewTokenStep(
            player.id,
            t.id,
            TokenStep(TokenStepKind.counter, d, counterName: entry.key),
            scope,
          ),
        ),
      _section(_phonePresentation ? 'Add to stack or split' : 'Add counter'),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _workspaceSearchField(
          query: query,
          label: 'Search counters or enter a custom name',
          displayLabel: 'Search or name a counter',
        ),
      ),
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: query,
        builder: (context, value, _) {
          final search = value.text.trim();
          final names = CounterDatabase.predefinedCounters
              .where(
                (name) => name.toLowerCase().contains(search.toLowerCase()),
              )
              .toList();
          void choose(String name) => _update(() {
            _selectedCounter = name;
            _field('$key.quantity', '1').text = '1';
          });
          return Column(
            children: [
              if (search.isNotEmpty &&
                  !names.any(
                    (name) => name.toLowerCase() == search.toLowerCase(),
                  ))
                ListTile(
                  leading: const Icon(Icons.add),
                  title: Text('Create “$search” counter'),
                  onTap: () => choose(search),
                ),
              for (final name in names)
                ListTile(
                  title: Text(name),
                  trailing: const Icon(Icons.add_circle_outline),
                  onTap: () => choose(name),
                ),
            ],
          );
        },
      ),
    ]);
  }

  Widget _tokenSplit(TokenState t) {
    final player = p!;
    final scope = _board.scope(player.id);
    final key = '${t.id}.split';
    final quantity = _field('$key.quantity', '1');
    final tappedFirst = _field('$key.tappedFirst', 'false').text == 'true';
    return _list([
      _section(
        t.name,
        detail:
            'Counters and artwork stay on both stacks. Splitting clears summoning sickness on both.',
      ),
      if (t.amount < 2)
        const Text('At least two tokens are needed to split this stack.'),
      if (t.amount >= 2) ...[
        _input(
          '$key.quantity',
          'Quantity to split',
          initial: '1',
          numeric: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: quantity,
          builder: (context, value, _) {
            final count =
                tryWholeNumber(value.text, min: 1, max: t.amount - 1) ?? 0;
            if (count < 1 || count >= t.amount) {
              return Text('Choose from 1 to ${t.amount - 1}.');
            }
            final movedTapped = tappedFirst
                ? min(t.tapped, count)
                : count - min(count, t.amount - t.tapped);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_phonePresentation)
                  _stepper(
                    'Split quantity',
                    count,
                    () => quantity.text =
                        '${max(1, (tryWholeNumber(quantity.text, min: 1, max: t.amount - 1) ?? 1) - 1)}',
                    () => quantity.text =
                        '${min(t.amount - 1, (tryWholeNumber(quantity.text, min: 1, max: t.amount - 1) ?? 1) + 1)}',
                    holdMinusStep: (amount) => quantity.text =
                        '${max(1, (tryWholeNumber(quantity.text, min: 1, max: t.amount - 1) ?? 1) - amount)}',
                    holdPlusStep: (amount) => quantity.text =
                        '${min(t.amount - 1, (tryWholeNumber(quantity.text, min: 1, max: t.amount - 1) ?? 1) + amount)}',
                    minimum: 1,
                    maximum: t.amount - 1,
                  ),
                _section(
                  'Result preview',
                  detail:
                      'Original: ${t.amount - count} total · ${t.tapped - movedTapped} tapped\nNew stack: $count total · $movedTapped tapped',
                ),
              ],
            );
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Move tapped tokens first'),
          subtitle: const Text('Off moves untapped tokens first.'),
          value: tappedFirst,
          onChanged: (value) =>
              _update(() => _field('$key.tappedFirst').text = '$value'),
        ),
        _button(
          'Split stack',
          () => _run(
            () => _board.splitToken(
              player.id,
              t.id,
              _integer('$key.quantity', min: 1, max: t.amount - 1),
              tappedFirst: tappedFirst,
              captured: scope,
            ),
            closeOnSuccess: true,
          ),
          icon: Icons.call_split,
          primary: true,
        ),
      ],
    ]);
  }

  Widget _tokenDetails(TokenState t) {
    final player = p!;
    final key = 'token.${t.id}';
    final scope = _board.scope(player.id);
    return _list([
      _section(
        t.name,
        detail:
            '${t.amount} total · ${t.tapped} tapped · ${t.summoningSick} summoning sick',
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _button(
            'Status',
            () => _go(WorkspacePage.tokenStatus, itemId: t.id),
            icon: Icons.tune,
          ),
          _button(
            'Counters',
            () => _go(WorkspacePage.tokenCounters, itemId: t.id),
            icon: Icons.add_circle_outline,
          ),
          _button(
            'Split',
            () => _go(WorkspacePage.tokenSplit, itemId: t.id),
            icon: Icons.call_split,
          ),
          _button(
            'Artwork',
            () => _go(WorkspacePage.tokenArtwork, itemId: t.id),
            icon: Icons.image_outlined,
          ),
          _button(
            'Copy one',
            () => _run(
              () => _board.copyToken(player.id, t.id),
              closeOnSuccess: true,
            ),
            icon: Icons.copy,
          ),
        ],
      ),
      const SizedBox(height: 12),
      const Text(
        'These properties also edit directly on the expanded token. Changes save on focus loss, Done, or dismissal.',
      ),
      _gameGrid([
        _input(
          '$key.name',
          'Name',
          initial: t.name,
          onCommitWithOriginal: (v, original) => _board.editToken(
            player.id,
            t.id,
            name: v,
            captured: scope,
            expectedFields: {'name': original},
          ),
        ),
        _input(
          '$key.pt',
          'Base power / toughness',
          initial: t.pt,
          onCommitWithOriginal: (v, original) => _board.editToken(
            player.id,
            t.id,
            pt: v,
            captured: scope,
            expectedFields: {'pt': original},
          ),
        ),
        _input(
          '$key.type',
          'Type',
          initial: t.type,
          onCommitWithOriginal: (v, original) => _board.editToken(
            player.id,
            t.id,
            type: v,
            captured: scope,
            expectedFields: {'type': original},
          ),
        ),
        _input(
          '$key.colors',
          'Color identity',
          initial: t.colors,
          onCommitWithOriginal: (v, original) => _board.editToken(
            player.id,
            t.id,
            colors: v.toUpperCase(),
            captured: scope,
            expectedFields: {'colors': original.toUpperCase()},
          ),
        ),
      ]),
      _input(
        '$key.abilities',
        'Abilities',
        initial: t.abilities,
        maxLines: 3,
        onCommitWithOriginal: (v, original) => _board.editToken(
          player.id,
          t.id,
          abilities: v,
          captured: scope,
          expectedFields: {'abilities': original},
        ),
      ),
      const SizedBox(height: 20),
      _button(
        'Delete stack',
        () => _confirm(
          'Delete ${t.name}?',
          'Remove this stack of ${t.amount} from $_seatName’s board. Undo is available in game history.',
          () => _board.deleteToken(player.id, t.id),
          button: 'Delete stack',
          destructive: _phonePresentation,
          closeOnSuccess: true,
        ),
        icon: Icons.delete_outline,
      ),
    ]);
  }
}
