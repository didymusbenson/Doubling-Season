import 'support/control_finders.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:tripling_table/ui/biohazard_icon.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doubling_season/models/token_definition.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/features/preset_service.dart';
import 'package:tripling_table/ui/table_theme.dart';
import 'package:tripling_table/ui/half_stepper.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';
import 'support/table_fixture.dart';

final _captureDirectory = Platform.environment['TABLET_CAPTURE_DIR'];
const _captureKey = ValueKey('polish-modal-renderer');
const _fixtureArt =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAIAAAABgCAIAAABaGO0eAAABbElEQVR4nO3bWw0CQRQEUcQgggRjmEMHdrCwPHaq73QlJWBun9/dy/V+M7AL/oLyBBCgOwEE6E4AAboTQIDuBBCgOwEE6E4AAboTQIDuBBDgcK/n43j4a/cB+Gj3cRK5AD/uPkUiFODv68caxAGcNH0sQxbAgvXTDFIAlk2fxhABgKwfYsADgOsnGMAA+Pq4AQmA755gIEArAL54iAEDgG+dYyBAHwC+cpTBagB83zQDAQTIa1sAfNlAAwEEiGxDAHzTTAMBBEhNAAEEEEAAAQQQQAABBBBAAAEEEEAAAaYCzDJYtokAAkS2J8AUg5WDCCBAXjsD5BssXsOvo8n1BWgFyDRAdvAfMXJ9AboBcgzABfxTnlw/AoA1wG+PAKAM8KuDABYz4JeGAqwxwG+MBjiVAb9rDMAZBvhFwwD+JYG/fzzAdxL4azcE2DIBBOhOAAG6E0CA7gQQoDsBBOhOAAG6E0CA7gQQoDsB4N7vK09igIP+QwAAAABJRU5ErkJggg==';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Mana',
    )..addFont(rootBundle.load('assets/fonts/mana.ttf'))).load();
    for (final font in {
      'sans-serif': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf',
    }.entries) {
      Directory? sdk = File(Platform.resolvedExecutable).parent;
      while (sdk != null &&
          !Directory(
            '${sdk.path}/bin/cache/artifacts/material_fonts',
          ).existsSync()) {
        final parent = sdk.parent;
        sdk = parent.path == sdk.path ? null : parent;
      }
      if (sdk == null) {
        throw StateError(
          'Flutter material fonts are required for visual-fit tests.',
        );
      }
      final file = File(
        '${sdk.path}/bin/cache/artifacts/material_fonts/${font.value}',
      );
      if (await file.exists()) {
        await (FontLoader(
          font.key,
        )..addFont(file.readAsBytes().then(ByteData.sublistView))).load();
      }
    }
    if (_captureDirectory != null) {
      await Directory(_captureDirectory!).create(recursive: true);
    }
  });

  Future<void> capture(WidgetTester tester, String name) async {
    if (_captureDirectory == null) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_captureKey),
    );
    await tester.runAsync(() async {
      final pixels = await boundary.toImage(pixelRatio: 1);
      try {
        final bytes = (await pixels.toByteData(
          format: ui.ImageByteFormat.png,
        ))!;
        await File(
          '$_captureDirectory/flutter-renderer-$name.png',
        ).writeAsBytes(bytes.buffer.asUint8List());
      } finally {
        pixels.dispose();
      }
    });
  }

  Future<void> reveal(WidgetTester tester, Finder target) async {
    // Forms now scroll within a fixed shell. Reveal lazily built children without
    // weakening their actual hit-target assertions.
    if (target.evaluate().isEmpty) {
      final lists = find.byType(ListView).evaluate().toList();
      for (final list in lists) {
        final scrolls = find.descendant(
          of: find.byWidget(list.widget),
          matching: find.byType(Scrollable),
        );
        if (scrolls.evaluate().isEmpty) continue;
        final state = tester.state<ScrollableState>(scrolls.first);
        for (
          double offset = 0;
          offset <= state.position.maxScrollExtent + 1;
          offset += 160
        ) {
          state.position.jumpTo(
            offset.clamp(0, state.position.maxScrollExtent),
          );
          await tester.pumpAndSettle();
          if (target.evaluate().isNotEmpty) break;
        }
        if (target.evaluate().isNotEmpty) break;
        state.position.jumpTo(state.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
    }
    expect(target, findsOneWidget);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
  }

  const scenes = <String, WorkspacePage>{
    'player-details': WorkspacePage.player,
    'appearance': WorkspacePage.player,
    'edit-commanders': WorkspacePage.player,
    'commander-grid': WorkspacePage.commanderDamage,
    'commander-setup': WorkspacePage.player,
    'counters': WorkspacePage.counters,
    'mana': WorkspacePage.utilities,
    'storm': WorkspacePage.utilities,
    'utility-selection': WorkspacePage.utilities,
    'rules': WorkspacePage.rules,
    'existing-custom-effects': WorkspacePage.rules,
    'dice': WorkspacePage.dice,
    'reset-new-game': WorkspacePage.reset,
    'reset-three-player': WorkspacePage.reset,
    'reset-archives': WorkspacePage.archives,
    'reset-wipes': WorkspacePage.boardWipes,
    'presets': WorkspacePage.presets,
    'token-search': WorkspacePage.tokens,
    'token-create': WorkspacePage.tokens,
    'token-custom': WorkspacePage.tokens,
    'token-status': WorkspacePage.tokenStatus,
    'token-counters': WorkspacePage.tokenCounters,
    'token-split': WorkspacePage.tokenSplit,
    'token-art': WorkspacePage.tokenArtwork,
    'token-art-many': WorkspacePage.tokenArtwork,
    'token-art-empty': WorkspacePage.tokenArtwork,
    'token-art-preview': WorkspacePage.tokenArtwork,
    'token-details': WorkspacePage.token,
    'token-summary': WorkspacePage.tokenSummary,
    'settings': WorkspacePage.settings,
    'history': WorkspacePage.history,
  };

  for (final size in [
    const Size(1133, 744),
    const Size(744, 1133),
    const Size(1366, 1024),
    const Size(320, 568),
  ]) {
    for (final scene in scenes.entries.where(
      (scene) => size.width != 320 || scene.key == 'token-search',
    )) {
      for (final turns in [
        0,
        if (size.width == 1133 &&
            {
              'player-details',
              'mana',
              'token-status',
              'commander-grid',
              'counters',
              'reset-new-game',
              'reset-three-player',
              'token-art',
              'token-art-many',
              'token-art-empty',
              'token-art-preview',
              'token-create',
              'rules',
              'dice',
            }.contains(scene.key))
          2,
      ]) {
        testWidgets(
          'populated ${scene.key} at $size facing $turns stays readable and dismisses without clickthrough',
          (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = size;
            tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
            addTearDown(tester.view.reset);
            final state = stateWithTokens(
              [
                sampleToken(
                  id: 'polish-token',
                  name: 'Goblin',
                  artworkUrl: _fixtureArt,
                  type: 'Creature — Goblin',
                  colors: 'R',
                  amount: 12,
                  tapped: 4,
                  sick: 3,
                  plusOne: 2,
                  abilities: 'Haste',
                  counters: {'charge': 3},
                ),
                sampleToken(
                  id: 'polish-token-2',
                  name: 'Treasure',
                  pt: '',
                  type: 'Artifact — Treasure',
                  amount: 8,
                  tapped: 0,
                  sick: 0,
                  colors: '',
                ),
              ],
              modifiers: ['doubling_season'],
            );
            final player = state.session.players.first;
            if (scene.key == 'existing-custom-effects') {
              player.rules.add(
                ModifierSource(
                  id: 'existing-custom',
                  ownerPlayerId: player.id,
                  definitionId: 'custom',
                  name: 'Saved custom effect',
                  count: 1,
                  enabled: true,
                ),
              );
            }
            player.counters.addAll({
              'energy': 5,
              'poison': 2,
              'experience': 3,
              'radiation': 1,
            });
            player.mana.addAll({
              'W': 6,
              'U': 2,
              'B': 1,
              'R': 3,
              'G': 5,
              'C': 2,
            });
            player.utilities.firstWhere((u) => u.kind == 'storm_count').value =
                7;
            state.session.commanders = [
              CommanderSource(
                id: 'partner-a',
                ownerPlayerId: state.session.players[1].id,
                name: 'Partner A',
              ),
              CommanderSource(
                id: 'partner-b',
                ownerPlayerId: state.session.players[1].id,
                name: 'Partner B',
              ),
              CommanderSource(
                id: 'self',
                ownerPlayerId: player.id,
                name: 'Own commander',
              ),
            ];
            player.commanderDamage.addAll({
              'partner-a': 6,
              'partner-b': 2,
              'self': 1,
            });
            if (scene.key == 'token-art-many') {
              player.tokens.first.artworkOptions.addAll([
                for (var index = 0; index < 20; index++)
                  {
                    'url': _fixtureArt,
                    'set': 'Fixture $index',
                    'artist': 'Synthetic image',
                  },
              ]);
            }
            if (scene.key == 'token-art-empty') {
              player.tokens.first.artworkUrl = null;
              player.tokens.first.artworkOptions.clear();
              player.tokens.first.definitionId = 'no-art-fixture';
            }
            final f = TableFixture(state);
            await f.initialize();
            addTearDown(() async {
              try {
                if (byControlLabel('Close workspace').evaluate().isNotEmpty) {
                  await tester.tap(byControlLabel('Close workspace'));
                  await tester.pumpAndSettle();
                }
              } finally {
                await tester.pumpWidget(const SizedBox.shrink());
                await tester.pumpAndSettle();
                f.dispose();
              }
            });
            f.catalog.loaded = true;
            final definition = TokenDefinition(
              name: 'Goblin',
              abilities: 'Haste',
              pt: '1/1',
              colors: 'R',
              type: 'Creature — Goblin',
              popularity: 1,
              artwork: [
                ArtworkVariant(
                  set: 'Fixture',
                  url: _fixtureArt,
                  artist: 'Synthetic test image',
                ),
              ],
            );
            await f.catalog.saveCustom(definition);
            await PresetService(
              f.controller,
              f.catalog,
            ).save(f.playerId, 'Weekend Goblins');
            await f.controller.adjustLife(f.playerId, -3);
            if (scene.key == 'reset-archives') {
              await f.controller.resetGame(keepBoard: true);
            }
            final item = scene.key == 'mana'
                ? f.player.utilities.firstWhere((u) => u.kind == 'mana_pool').id
                : scene.key == 'storm'
                ? f.player.utilities
                      .firstWhere((u) => u.kind == 'storm_count')
                      .id
                : scene.key.startsWith('token-') &&
                      !{
                        'token-search',
                        'token-create',
                        'token-custom',
                      }.contains(scene.key)
                ? 'polish-token'
                : null;
            var launches = 0;
            await tester.pumpWidget(
              RepaintBoundary(
                key: _captureKey,
                child: MaterialApp(
                  theme: tableTheme(Brightness.dark),
                  home: Scaffold(
                    body: Builder(
                      builder: (context) => Center(
                        child: TextButton(
                          onPressed: () {
                            launches++;
                            showTableWorkspace(
                              context,
                              f.controller,
                              catalog: f.catalog,
                              seatId:
                                  {
                                    'dice',
                                    'reset-archives',
                                    'reset-new-game',
                                    'reset-three-player',
                                    'reset-wipes',
                                    'history',
                                    'settings',
                                  }.contains(scene.key)
                                  ? null
                                  : f.player.seatId,
                              initialPage: scene.value,
                              itemId: item,
                              quarterTurns: turns,
                            );
                          },
                          child: const Text('Open audit state'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.tap(find.text('Open audit state'));
            await tester.pumpAndSettle();
            switch (scene.key) {
              case 'appearance':
                await reveal(tester, find.text('Name & color'));
              case 'edit-commanders':
                await reveal(tester, find.text('Has partner'));
              case 'commander-setup':
                await reveal(tester, find.text('Has partner'));
              case 'token-create':
                await tester.tap(find.widgetWithText(ChoiceChip, 'Custom'));
                await tester.pumpAndSettle();
                await tester.tap(find.text('Goblin · 1/1').first);
              case 'token-custom':
                await tester.tap(find.text('Custom token'));
              case 'reset-three-player':
                await tester.tap(byControlLabel('3 players'));
              case 'existing-custom-effects':
                await reveal(tester, find.text('Saved custom effect'));
                expect(find.text('Create a custom rule'), findsNothing);
              case 'token-art-preview':
                await reveal(tester, find.text('TEST').last);
                await tester.tap(find.text('TEST').last);
                await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 80)),
                );
              case 'dice':
                final roll = find.byKey(const ValueKey('dice-roll-button'));
                await reveal(tester, roll);
                await tester.tap(roll);
            }
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '${scene.key} layout',
            );
            expect(
              byControlLabel('Close workspace').hitTestable(),
              findsOneWidget,
            );
            final frameFinder =
                find
                    .byKey(const ValueKey('context-workspace'))
                    .evaluate()
                    .isNotEmpty
                ? find.byKey(const ValueKey('context-workspace'))
                : find.byKey(const ValueKey('commander-workspace'));
            final frameSize = tester.getSize(frameFinder);
            final safeViewport = Size(size.width, size.height - 44);
            final localViewport = turns.isOdd
                ? Size(safeViewport.height, safeViewport.width)
                : safeViewport;
            final combined = find
                .byKey(const ValueKey('commander-workspace'))
                .evaluate()
                .isNotEmpty;
            expect(
              frameSize.width,
              math.min(
                combined
                    ? 620
                    : scene.key == 'storm'
                    ? 560
                    : scene.value == WorkspacePage.tokenSummary ||
                          scene.value == WorkspacePage.player
                    ? 600
                    : 720,
                localViewport.width - 32,
              ),
            );
            if (combined ||
                scene.key == 'token-create' ||
                scene.value == WorkspacePage.player ||
                scene.value == WorkspacePage.utilities) {
              expect(frameSize.height, greaterThanOrEqualTo(44));
              expect(
                frameSize.height,
                lessThanOrEqualTo(math.min(640, localViewport.height - 32)),
              );
            } else {
              expect(
                frameSize.height,
                math.min(640, localViewport.height - 32),
              );
            }
            final frameBox = tester.renderObject<RenderBox>(frameFinder);
            final globalFrame = MatrixUtils.transformRect(
              frameBox.getTransformTo(null),
              Offset.zero & frameBox.size,
            );
            expect(globalFrame.left, greaterThanOrEqualTo(16 - .01));
            expect(globalFrame.right, lessThanOrEqualTo(size.width - 16 + .01));
            expect(globalFrame.top, greaterThanOrEqualTo(24 + 16 - .01));
            expect(
              globalFrame.bottom,
              lessThanOrEqualTo(size.height - 20 - 16 + .01),
            );
            expect(globalFrame.center.dx, closeTo(size.width / 2, .01));
            expect(
              globalFrame.center.dy,
              closeTo((24 + size.height - 20) / 2, .01),
            );
            if (scene.value == WorkspacePage.player) {
              // The appearance, commander setup and edit-commanders audit
              // scenes all open the same seat-local customization route.
              // Its new content-sized frame should show every control at
              // tablet sizes, with no cropping or overlap with dismissal.
              final frame = tester.renderObject<RenderBox>(frameFinder);
              Rect local(Finder target) {
                final box = tester.renderObject<RenderBox>(target);
                return MatrixUtils.transformRect(
                  box.getTransformTo(frame),
                  Offset.zero & box.size,
                );
              }

              final title = find.byKey(
                const ValueKey('player-appearance-title'),
              );
              expect(title.hitTestable(), findsOneWidget);
              final partner = find.widgetWithText(
                SwitchListTile,
                'Has partner',
              );
              final track = find.widgetWithText(
                SwitchListTile,
                'Track Summoning Sickness',
              );
              final close = local(byControlLabel('Close workspace'));
              expect(
                local(title).center.dx,
                closeTo(frame.size.width / 2, .01),
              );
              for (final target in [
                find.byType(TextField),
                partner,
                track,
                find.widgetWithText(OutlinedButton, 'Search token art'),
                find.widgetWithText(OutlinedButton, 'Saved setups'),
              ]) {
                expect(target.hitTestable(), findsOneWidget);
                final bounds = local(target);
                expect(bounds.left, greaterThanOrEqualTo(0));
                expect(bounds.top, greaterThanOrEqualTo(close.bottom));
                expect(bounds.right, lessThanOrEqualTo(frame.size.width));
                expect(bounds.bottom, lessThanOrEqualTo(frame.size.height));
                expect(bounds.overlaps(close), isFalse);
              }
              expect(
                frame.size.height -
                    local(find.widgetWithText(Card, 'Seat options')).bottom,
                inInclusiveRange(12, 26),
                reason:
                    'Content-sized appearance keeps the final panel inside the frame without a blank footer.',
              );
              if (scene.key == 'commander-setup' ||
                  scene.key == 'edit-commanders') {
                expect(f.controller.session.hasPartner(f.playerId), isFalse);
                await tester.tap(partner);
                await tester.pumpAndSettle();
                expect(f.controller.session.hasPartner(f.playerId), isTrue);
                expect(
                  f.controller.session.hasPartner(
                    f.controller.session.players[1].id,
                  ),
                  isTrue,
                );
                await tester.tap(partner);
                await tester.pumpAndSettle();
                expect(f.controller.session.hasPartner(f.playerId), isFalse);
                expect(
                  f.controller.session.hasPartner(
                    f.controller.session.players[1].id,
                  ),
                  isTrue,
                );
              }
            }
            if (scene.key == 'counters') {
              expect(find.byType(TextField), findsNothing);
              final grid = tester.renderObject<RenderBox>(
                find.byWidgetPredicate(
                  (widget) =>
                      widget is Semantics &&
                      widget.properties.identifier == 'player-counter-chips',
                ),
              );
              final chips = <Rect>[];
              for (final name in [
                'energy',
                'poison',
                'experience',
                'radiation',
              ]) {
                expect(byControlLabel('Set $name total'), findsNothing);
                final chipFinder = find.byKey(ValueKey('player-counter-$name'));
                await reveal(tester, chipFinder);
                if (name == 'radiation') {
                  expect(
                    find.descendant(
                      of: chipFinder,
                      matching: find.byType(BiohazardIcon),
                    ),
                    findsOneWidget,
                  );
                }
                if (name == 'poison') {
                  expect(
                    find.descendant(
                      of: chipFinder,
                      matching: find.byIcon(Icons.science_outlined),
                    ),
                    findsOneWidget,
                  );
                }
                final chip = tester.renderObject<RenderBox>(chipFinder);
                final chipRect = MatrixUtils.transformRect(
                  chip.getTransformTo(grid),
                  Offset.zero & chip.size,
                );
                expect(chipRect.left, greaterThanOrEqualTo(-.01));
                expect(
                  chipRect.right,
                  lessThanOrEqualTo(grid.size.width + .01),
                );
                expect(chipRect.height, greaterThanOrEqualTo(44));
                if (grid.size.width >= 288) {
                  expect(
                    chipRect.width,
                    lessThan(grid.size.width * .6),
                    reason:
                        'Inline counter chips share a row when space permits.',
                  );
                }
                for (final earlier in chips) {
                  expect(chipRect.overlaps(earlier), isFalse);
                }
                chips.add(chipRect);
                final stepper = find.descendant(
                  of: chipFinder,
                  matching: find.byWidgetPredicate(
                    (w) => w is HalfStepper && w.label == name,
                  ),
                );
                final stepperBox = tester.renderObject<RenderBox>(stepper);
                final stepped = MatrixUtils.transformRect(
                  stepperBox.getTransformTo(chip),
                  Offset.zero & stepperBox.size,
                );
                final halves = <Rect>[];
                for (final action in ['Decrease', 'Increase']) {
                  final half = find.descendant(
                    of: stepper,
                    matching: find.byWidgetPredicate(
                      (w) =>
                          w is Semantics &&
                          w.properties.label == '$action $name',
                    ),
                  );
                  expect(half.hitTestable(), findsOneWidget);
                  final box = tester.renderObject<RenderBox>(half);
                  final rect = MatrixUtils.transformRect(
                    box.getTransformTo(chip),
                    Offset.zero & box.size,
                  );
                  expect(rect.width, greaterThanOrEqualTo(44));
                  expect(rect.height, greaterThanOrEqualTo(44));
                  expect(rect.top, closeTo(stepped.top, .01));
                  expect(rect.bottom, closeTo(stepped.bottom, .01));
                  halves.add(rect);
                }
                expect(halves[0].left, closeTo(stepped.left, .01));
                expect(halves[0].right, closeTo(halves[1].left, .01));
                expect(halves[1].right, closeTo(stepped.right, .01));
                expect(stepped.left, closeTo(0, .01));
                expect(stepped.right, closeTo(chip.size.width, .01));

                // Tap both rendered local halves through their lower label
                // region. The same coordinates work when the modal is rotated.
                final before = Map<String, int>.of(f.player.counters);
                final life = f.player.life;
                await tester.tapAt(
                  chip.localToGlobal(
                    Offset(halves[1].center.dx, halves[1].bottom - 8),
                  ),
                );
                await tester.pumpAndSettle();
                expect(f.player.counters[name], before[name]! + 1);
                await tester.tapAt(
                  chip.localToGlobal(
                    Offset(halves[0].center.dx, halves[0].bottom - 8),
                  ),
                );
                await tester.pumpAndSettle();
                expect(f.player.counters, before);
                expect(f.player.life, life);
              }
              for (final rect in chips) {
                expect(rect.width, closeTo(chips.first.width, .01));
                expect(rect.height, closeTo(chips.first.height, .01));
              }
            }
            if (scene.key == 'rules') {
              expect(find.textContaining('Owned by'), findsNothing);
              expect(
                find.text('Global · applies to the entire table'),
                findsOneWidget,
              );
              expect(find.text('Create a custom rule'), findsNothing);
            }
            if (scene.key == 'reset-new-game') {
              expect(find.byType(TextField), findsNothing);
              for (final life in ['20', '30', '40', 'Custom']) {
                expect(
                  find.widgetWithText(ChoiceChip, life).hitTestable(),
                  findsOneWidget,
                );
              }
            }
            if ({'reset-new-game', 'reset-three-player'}.contains(scene.key)) {
              final frame = tester.renderObject<RenderBox>(
                find.byKey(const ValueKey('context-workspace')),
              );
              if (scene.key == 'reset-three-player') {
                expect(
                  frame.size.height,
                  math.min(640, localViewport.height - 32),
                );
              }
              for (final label in ['Keep seats', 'Reset everything']) {
                final button = find.widgetWithText(OutlinedButton, label);
                await reveal(tester, button);
                final box = tester.renderObject<RenderBox>(button);
                final bounds = MatrixUtils.transformRect(
                  box.getTransformTo(frame),
                  Offset.zero & box.size,
                );
                expect(bounds.top, greaterThanOrEqualTo(0));
                expect(
                  bounds.bottom,
                  lessThanOrEqualTo(frame.size.height - 12),
                  reason: '$label fits wholly inside the reset modal',
                );
                expect(button.hitTestable(), findsOneWidget);
              }
            }
            if (scene.key == 'token-create') {
              final chips = [
                for (final n in [1, 2, 3, 4, 5])
                  find.widgetWithText(ChoiceChip, '$n'),
              ];
              final parent = tester.renderObject<RenderBox>(
                find.byKey(const ValueKey('context-workspace')),
              );
              final chipBounds = <Rect>[];
              for (final chip in chips) {
                await reveal(tester, chip);
                final box = tester.renderObject<RenderBox>(chip);
                final bounds = MatrixUtils.transformRect(
                  box.getTransformTo(parent),
                  Offset.zero & box.size,
                );
                expect(bounds.left, greaterThanOrEqualTo(0));
                expect(bounds.right, lessThanOrEqualTo(parent.size.width));
                expect(bounds.height, greaterThanOrEqualTo(44));
                for (final earlier in chipBounds) {
                  expect(bounds.overlaps(earlier), isFalse);
                }
                chipBounds.add(bounds);
              }
              Rect localBounds(Finder target) {
                final box = tester.renderObject<RenderBox>(target);
                return MatrixUtils.transformRect(
                  box.getTransformTo(parent),
                  Offset.zero & box.size,
                );
              }

              final create = localBounds(
                find.widgetWithText(FilledButton, 'Create tokens'),
              );
              // The quantity field now lives BETWEEN two 48px endpoint
              // buttons. Align the Create button with the complete control,
              // not the embedded editable digits. Measure in the seat's
              // local coordinates so upside-down seats share the same rule.
              final quantity = localBounds(
                find.byKey(const ValueKey('creation-quantity-control')),
              );
              final digits = localBounds(find.byType(TextField).first);
              expect(create.left, closeTo(quantity.left, .01));
              expect(digits.left - quantity.left, greaterThanOrEqualTo(48));
              expect(quantity.right - digits.right, greaterThanOrEqualTo(48));
            }
            if (scene.key == 'token-art-many') {
              await reveal(tester, find.text('Preview image URL'));
              expect(
                find.text('Preview image URL').hitTestable(),
                findsOneWidget,
              );
              await reveal(tester, find.text('Fixture 19'));
            }
            if (scene.key == 'token-art-empty') {
              await reveal(tester, find.text('Preview image URL'));
              expect(
                find.text('Preview image URL').hitTestable(),
                findsOneWidget,
              );
            }
            if (scene.key == 'token-art-preview') {
              await reveal(tester, find.text('Use this artwork'));
              expect(
                find.text('Use this artwork').hitTestable(),
                findsOneWidget,
              );
            }
            if (scene.key == 'token-art') {
              await reveal(tester, find.text('Preview image URL'));
              expect(
                find.text('Preview image URL').hitTestable(),
                findsOneWidget,
              );
            }
            await capture(
              tester,
              '${scene.key}-${size.width.toInt()}x${size.height.toInt()}-turns$turns',
            );
            if (_captureDirectory != null && scene.key == 'token-search') {
              await tester.tap(find.byType(TextField));
              await tester.pumpAndSettle();
              await capture(
                tester,
                'token-search-keyboard-${size.width.toInt()}x${size.height.toInt()}',
              );
              expect(
                find.byKey(const ValueKey('custom-token-action')).hitTestable(),
                findsOneWidget,
              );
              await tester.tap(find.text('Done'));
              await tester.pumpAndSettle();
            }
            final snapshot = f.controller.session.toJson();
            await tester.tapAt(const Offset(1, 25));
            await tester.pumpAndSettle();
            expect(byControlLabel('Close workspace'), findsNothing);
            expect(launches, 1);
            expect(f.controller.session.toJson(), snapshot);
          },
        );
      }
    }
  }
}
