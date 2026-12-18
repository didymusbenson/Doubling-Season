import 'support/control_finders.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/ui/table_theme.dart';
import 'package:tripling_table/ui/table_modal_frame.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';

import 'support/table_fixture.dart';

// Optional captures are Flutter test renderer evidence, not native acceptance.
final _captureDirectory = kIsWeb
    ? null
    : Platform.environment['TABLET_CAPTURE_DIR'];
const _captureKey = ValueKey('utility-capture');

void main() {
  setUpAll(() async {
    if (_captureDirectory == null) return;
    await (FontLoader(
      'Mana',
    )..addFont(rootBundle.load('assets/fonts/mana.ttf'))).load();
    for (final font in {
      'sans-serif': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf',
    }.entries) {
      final file = File(
        '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/homebrew/share/flutter'}/bin/cache/artifacts/material_fonts/${font.value}',
      );
      if (await file.exists()) {
        await (FontLoader(
          font.key,
        )..addFont(file.readAsBytes().then(ByteData.sublistView))).load();
      }
    }
    await Directory(_captureDirectory!).create(recursive: true);
  });

  Future<void> capture(WidgetTester tester, String name) async {
    if (_captureDirectory == null) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_captureKey),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File(
          '$_captureDirectory/flutter-test-renderer-utility-$name.png',
        ).writeAsBytes(png.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }

  Future<void> reachable(
    WidgetTester tester,
    Finder target, {
    String? reason,
  }) async {
    expect(target, findsOneWidget, reason: reason);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget, reason: reason);
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await reachable(tester, target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> showUtility(
    WidgetTester tester,
    TableFixture fixture,
    UtilityState utility,
    Size size, {
    int quarterTurns = 0,
    double textScale = 1,
    VoidCallback? onBackgroundTap,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
    addTearDown(tester.view.reset);
    addTearDown(() async {
      if (byControlLabel('Close workspace').evaluate().isNotEmpty) {
        await tap(tester, byControlLabel('Close workspace'));
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
    fixture.catalog.loaded = true;
    await tester.pumpWidget(
      RepaintBoundary(
        key: _captureKey,
        child: MaterialApp(
          theme: tableTheme(Brightness.dark),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () {
                    onBackgroundTap?.call();
                    showTableWorkspace(
                      context,
                      fixture.controller,
                      catalog: fixture.catalog,
                      seatId: fixture.playerId,
                      initialPage: WorkspacePage.utilities,
                      itemId: utility.id,
                      quarterTurns: quarterTurns,
                    );
                  },
                  child: const Text('Open utility'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tap(tester, find.text('Open utility'));
    await tester.pumpAndSettle();
    final frame = tester.getSize(
      find.byKey(const ValueKey('context-workspace')),
    );
    final bounds = TableModalFrame.localSize(
      Size(size.width, size.height - 44),
      quarterTurns,
    );
    expect(frame.width, lessThanOrEqualTo(bounds.width));
    expect(frame.height, lessThanOrEqualTo(bounds.height));
  }

  Future<void> closeUtility(WidgetTester tester) async {
    await tap(tester, byControlLabel('Close workspace'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  }

  for (final size in [const Size(1133, 744), const Size(744, 1133)]) {
    testWidgets(
      'every utility exposes reachable options inside the bounded responsive shell at $size',
      (tester) async {
        final fixture = TableFixture();
        await fixture.initialize();
        addTearDown(fixture.dispose);
        // Exercise the actual catalog, including each special action's controls.
        final definitions = fixture.board.utilityDefinitions;
        for (final definition in definitions) {
          await fixture.board.addUtility(fixture.playerId, definition.id);
        }
        await fixture.board.createCustomUtility(
          fixture.playerId,
          name: 'Custom tracker',
        );
        await fixture.board.createCustomUtility(
          fixture.playerId,
          name: 'Custom toggle',
          toggle: true,
        );
        final ids = fixture.player.utilities.map((u) => u.id).toList();
        for (final id in ids) {
          final utility = fixture.player.utilities.firstWhere(
            (u) => u.id == id,
          );
          utility.artworkUrl = null;
          utility.configuration['artworkOptions'] = [];
          await showUtility(tester, fixture, utility, size);
          final detail = find.byKey(ValueKey('utility-detail-${utility.kind}'));
          expect(detail, findsOneWidget, reason: utility.kind);
          final frame = find.byKey(const ValueKey('context-workspace'));
          final title = find.byKey(const ValueKey('utility-panel-title'));
          expect(
            tester.getCenter(title).dx,
            closeTo(tester.getCenter(frame).dx, 1),
            reason: utility.kind,
          );
          final back = find.byKey(const ValueKey('utility-back'));
          expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
          expect(find.text('All utilities'), findsNothing);
          if (utility.kind == 'storm_count') {
            expect(tester.getSize(frame).height, lessThan(350));
          }
          final custom = {
            'custom_tracker',
            'custom_toggle',
          }.contains(utility.kind);
          final fields = [
            for (final label in ['Name', 'Description'])
              find.byWidgetPredicate(
                (w) => w is TextField && w.decoration?.labelText == label,
              ),
          ];
          expect(
            find.byKey(const ValueKey('utility-panel-title')),
            findsOneWidget,
          );
          for (final field in fields) {
            if (custom) {
              await reachable(tester, field, reason: utility.kind);
            } else {
              expect(field, findsNothing, reason: utility.kind);
            }
          }
          if (custom) {
            expect(
              tester.getSize(fields.first).width,
              closeTo(tester.getSize(fields.last).width, 1),
            );
          }
          for (final control in [
            back,
            find.byKey(const ValueKey('utility-edit-artwork')),
          ]) {
            await reachable(tester, control, reason: utility.kind);
          }
          expect(byControlLabel('Remove this utility'), findsNothing);
          expect(byControlLabel('Restore to board'), findsNothing);
          expect(find.byIcon(Icons.close), findsOneWidget);
          expect(find.byType(ExpansionTile), findsNothing);
          if (utility.kind == 'mana_pool') {
            for (final color in PlayerState.manaColors) {
              final card = find.byKey(ValueKey('utility-mana-$color'));
              for (final control
                  in tester
                      .widgetList<Semantics>(
                        find.descendant(
                          of: card,
                          matching: find.byType(Semantics),
                        ),
                      )
                      .toList()) {
                final label = control.properties.label;
                if (label != null &&
                    label.isNotEmpty &&
                    (control.properties.button == true ||
                        find
                            .descendant(
                              of: find.byWidget(control),
                              matching: find.byType(IconButton),
                            )
                            .evaluate()
                            .isNotEmpty)) {
                  await reachable(tester, byControlLabel(label));
                }
              }
            }
            await reachable(tester, find.text('Empty unlocked mana'));
          } else if (utility.configuration['type'] == 'toggle') {
            await reachable(tester, find.byType(SwitchListTile));
          } else if (utility.configuration['actionOnly'] != true) {
            await reachable(tester, byControlLabel('Increase Value'));
            await reachable(tester, byControlLabel('Decrease Value'));
            final exact = find.widgetWithText(OutlinedButton, 'Set value');
            if ({
              'storm_count',
              UtilityState.speedKind,
            }.contains(utility.kind)) {
              expect(exact, findsNothing);
            } else {
              await reachable(tester, exact);
            }
          }
          if (utility.configuration['hasAction'] == true) {
            final label = utility.kind == 'brudiclad_telchor_engineer'
                ? 'Create Myr & skip transformation'
                : utility.configuration['actionButtonText'] as String;
            await reachable(tester, find.text(label), reason: utility.kind);
            if (utility.kind == 'cathars_crusade') {
              await reachable(tester, find.text('Quick +1/+1 to creatures'));
            }
          }
          expect(tester.takeException(), isNull, reason: utility.kind);
          if ({
            'mana_pool',
            'storm_count',
            'cathars_crusade',
            'the_ring',
          }.contains(utility.kind)) {
            await capture(
              tester,
              '${utility.kind}-${size.width.toInt()}x${size.height.toInt()}',
            );
          }
          await closeUtility(tester);
        }
        expect(
          definitions.map((d) => d.id),
          containsAll([
            'mana_pool',
            'storm_count',
            'krenko_mob_boss',
            'krenko_tin_street',
            'cathars_crusade',
            'academy_manufactor',
            'rhys_the_redeemed',
            'hare_apparent',
            'brudiclad_telchor_engineer',
          ]),
        );
      },
    );
  }

  for (final turns in [0, 1, 3]) {
    testWidgets(
      'large text keeps a long centered title, back, and close distinct at seat rotation $turns',
      (tester) async {
        final fixture = TableFixture();
        await fixture.initialize();
        addTearDown(fixture.dispose);
        await fixture.board.addUtility(
          fixture.playerId,
          'the_unbeatable_squirrel_girl',
        );
        final utility = fixture.player.utilities.firstWhere(
          (u) => u.kind == 'the_unbeatable_squirrel_girl',
        );
        utility.artworkUrl = null;
        await showUtility(
          tester,
          fixture,
          utility,
          turns == 0 ? const Size(320, 700) : const Size(700, 364),
          quarterTurns: turns,
          textScale: 1.5,
        );
        final frame = tester.renderObject<RenderBox>(
          find.byKey(const ValueKey('context-workspace')),
        );
        final title = find.byKey(const ValueKey('utility-panel-title'));
        final back = find.byKey(const ValueKey('utility-back'));
        final x = byControlLabel('Close workspace');
        expect(
          frame.globalToLocal(tester.getCenter(title)).dx,
          closeTo(frame.size.width / 2, 1),
        );
        for (final control in [back, x]) {
          expect(control.hitTestable(), findsOneWidget);
          expect(
            tester.getRect(control).overlaps(tester.getRect(title)),
            isFalse,
          );
        }
        await reachable(tester, find.text('Make Squirrels'));
        expect(tester.takeException(), isNull);
        await closeUtility(tester);
      },
    );
  }

  testWidgets(
    'expanded Krenko resolves against the live board and keeps a typed correction',
    (tester) async {
      final fixture = TableFixture();
      await fixture.initialize();
      addTearDown(fixture.dispose);
      await fixture.board.addUtility(fixture.playerId, 'krenko_mob_boss');
      final utility = fixture.player.utilities.firstWhere(
        (u) => u.kind == 'krenko_mob_boss',
      );
      // A retained minimal utility can lack display/action metadata; resolve its
      // actual catalog controls without rewriting the saved configuration.
      utility.configuration.clear();
      utility.artworkUrl = null;
      final otherSeat = fixture.controller.session.players[1].toJson();
      await showUtility(tester, fixture, utility, const Size(1133, 744));
      final breadcrumb = find.byKey(const ValueKey('utility-back'));
      expect(tester.getSize(breadcrumb).height, greaterThanOrEqualTo(48));
      expect(
        find.widgetWithText(OutlinedButton, 'All utilities'),
        findsNothing,
      );
      await tap(tester, byControlLabel('Increase Value'));
      await tap(tester, find.text('Set value'));
      await tap(tester, find.byKey(const ValueKey('utility-digit-1')));
      await tap(tester, find.byKey(const ValueKey('utility-digit-2')));
      await fixture.board.adjustUtility(fixture.playerId, utility.id, 1);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('utility-exact-draft')))
            .data,
        '12',
      );
      expect(find.byType(EditableText), findsNothing);
      await capture(tester, 'krenko-keypad-1133x744');
      await tap(tester, find.text('Cancel'));
      await tap(tester, find.text('Make Goblins'));
      expect(
        fixture.player.tokens
            .where((t) => t.name == 'Goblin')
            .fold<int>(0, (n, t) => n + t.amount),
        3,
      );
      await tap(tester, find.text('Make Goblins'));
      expect(
        fixture.player.tokens
            .where((t) => t.name == 'Goblin')
            .fold<int>(0, (n, t) => n + t.amount),
        9,
      );
      expect(fixture.controller.session.players[1].toJson(), otherSeat);
      await closeUtility(tester);
    },
  );

  testWidgets(
    'compact mana actions preserve locks, conversion, and seat scope',
    (tester) async {
      final fixture = TableFixture();
      await fixture.initialize();
      addTearDown(fixture.dispose);
      final utility = fixture.player.utilities.firstWhere(
        (u) => u.kind == 'mana_pool',
      );
      final otherSeat = fixture.controller.session.players[1].toJson();
      await showUtility(tester, fixture, utility, const Size(1133, 744));
      await tap(tester, byControlLabel('Increase White mana'));
      await tester.pumpAndSettle();
      await tester.longPress(byControlLabel('Increase White mana'));
      await tester.pumpAndSettle();
      expect(fixture.player.mana['W'], 11);
      await tap(tester, byControlLabel('Lock White mana for Empty'));
      await tester.pumpAndSettle();
      await tap(tester, byControlLabel('Increase Blue mana'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Empty unlocked mana'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Empty unlocked mana'),
      );
      await tester.pumpAndSettle();
      expect(fixture.player.mana['W'], 11);
      expect(fixture.player.mana['U'], 0);
      await tap(tester, byControlLabel('Convert all mana to Blue'));
      await tester.pumpAndSettle();
      expect(fixture.player.mana['W'], 0);
      expect(fixture.player.mana['U'], 11);
      expect(fixture.player.manaLocks, contains('W'));
      expect(fixture.controller.session.players[1].toJson(), otherSeat);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
      await closeUtility(tester);
    },
  );

  testWidgets(
    'utility art has a separate scroll area and tapaway consumes input',
    (tester) async {
      final fixture = TableFixture();
      await fixture.initialize();
      addTearDown(fixture.dispose);
      final utility = fixture.player.utilities.firstWhere(
        (u) => u.kind == 'storm_count',
      );
      const image =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      utility.artworkUrl = image;
      utility.configuration['artworkOptions'] = [
        {'url': image, 'artist': 'Ada Art', 'set': 'TEST'},
      ];
      var backgroundTaps = 0;
      await showUtility(
        tester,
        fixture,
        utility,
        const Size(744, 1133),
        onBackgroundTap: () => backgroundTaps++,
      );
      final credit = find.textContaining('Ada Art');
      expect(credit, findsOneWidget);
      final frame = find.byKey(const ValueKey('context-workspace'));
      expect(tester.getCenter(credit).dx, lessThan(tester.getCenter(frame).dx));
      expect(
        tester.getCenter(credit).dy,
        greaterThan(tester.getCenter(byControlLabel('Increase Value')).dy),
      );
      await tap(tester, find.byKey(const ValueKey('utility-edit-artwork')));
      await tester.pumpAndSettle();
      expect(find.text('Upload utility artwork').hitTestable(), findsOneWidget);
      expect(find.text('Utility controls').hitTestable(), findsOneWidget);
      await tap(tester, find.text('Utility controls'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('utility-panel-title')).hitTestable(),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(4, 500));
      await tester.pumpAndSettle();
      expect(byControlLabel('Close workspace'), findsNothing);
      expect(backgroundTaps, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'utility properties commit before artwork navigation and toggle stays scoped',
    (tester) async {
      final fixture = TableFixture();
      await fixture.initialize();
      addTearDown(fixture.dispose);
      await fixture.board.createCustomUtility(
        fixture.playerId,
        name: 'Custom blessing',
        toggle: true,
      );
      final utility = fixture.player.utilities.firstWhere(
        (u) => u.kind == 'custom_toggle',
      );
      utility.artworkUrl = null;
      utility.configuration['artworkOptions'] = [];
      final otherSeat = fixture.controller.session.players[1].toJson();
      await showUtility(tester, fixture, utility, const Size(744, 1133));
      await tap(tester, find.byType(Switch));
      await tester.pumpAndSettle();
      expect(
        fixture.player.utilities.firstWhere((u) => u.id == utility.id).isActive,
        isTrue,
      );
      expect(fixture.player.citysBlessing, isFalse);
      for (final entry in {
        'Name': 'Ascended',
        'Description': 'Saved utility description',
      }.entries) {
        final field = tester.widget<TextField>(
          find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.labelText == entry.key,
          ),
        );
        field.controller!.text = entry.value;
      }
      await tester.pump();
      await tap(tester, find.byKey(const ValueKey('utility-edit-artwork')));
      await tester.pumpAndSettle();
      final saved = fixture.player.utilities.firstWhere(
        (u) => u.id == utility.id,
      );
      expect(saved.name, 'Ascended');
      expect(saved.description, 'Saved utility description');
      expect(fixture.controller.session.players[1].toJson(), otherSeat);
      expect(tester.takeException(), isNull);
      await closeUtility(tester);
    },
  );

  for (final size in [const Size(1133, 744), const Size(744, 1133)]) {
    testWidgets('Brudiclad chooses and confirms in the same view at $size', (
      tester,
    ) async {
      final fixture = TableFixture(
        stateWithTokens([
          sampleToken(),
          sampleToken(
            id: 'bat',
            name: 'Bat',
            pt: '1/1',
            type: 'Creature — Bat Token',
            abilities: 'Flying',
            colors: 'B',
          ),
          sampleToken(
            id: 'bear',
            name: 'Bear',
            pt: '2/2',
            type: 'Creature — Bear Token',
            abilities: 'Vigilance',
            colors: 'G',
          ),
          sampleToken(
            id: 'empty',
            name: 'Empty',
            amount: 0,
            tapped: 0,
            sick: 0,
          ),
        ]),
      );
      await fixture.initialize();
      addTearDown(fixture.dispose);
      await fixture.board.addUtility(
        fixture.playerId,
        'brudiclad_telchor_engineer',
      );
      final utility = fixture.player.utilities.last;
      utility.artworkUrl = null;
      final before = fixture.player.tokens.map((t) => t.toJson()).toList();
      final otherSeat = fixture.controller.session.players[1].toJson();
      await showUtility(tester, fixture, utility, size);
      final panel = find.byKey(
        const ValueKey('utility-detail-brudiclad_telchor_engineer'),
      );
      final confirm = find.byKey(const ValueKey('utility-transform-confirm'));
      final bat = find.byKey(const ValueKey('utility-transform-existing-bat'));
      final bear = find.byKey(
        const ValueKey('utility-transform-existing-bear'),
      );
      bool ready() => tester.widget<FilledButton>(confirm).onPressed != null;
      expect(ready(), isFalse);
      expect(
        find.byKey(const ValueKey('utility-transform-existing-empty')),
        findsNothing,
      );
      await tap(tester, bat);
      expect(tester.widget<ListTile>(bat).selected, isTrue);
      expect(ready(), isTrue);
      expect(panel, findsOneWidget);
      expect(fixture.player.tokens.map((t) => t.toJson()).toList(), before);
      await tap(tester, find.text('Cancel selection'));
      expect(ready(), isFalse);
      expect(fixture.player.tokens.map((t) => t.toJson()).toList(), before);
      await tap(tester, bat);
      await fixture.controller.adjustLife(fixture.playerId, -1);
      await tester.pumpAndSettle();
      expect(ready(), isFalse);
      expect(
        find.text('The board changed. Choose a token again.'),
        findsOneWidget,
      );
      await tap(tester, bear);
      expect(tester.widget<ListTile>(bear).selected, isTrue);
      expect(tester.widget<ListTile>(bat).selected, isFalse);
      expect(panel, findsOneWidget);
      await capture(
        tester,
        'brudiclad-${size.width.toInt()}x${size.height.toInt()}',
      );
      await tap(tester, confirm);
      expect(panel, findsOneWidget);
      expect(ready(), isFalse);
      final nonempty = fixture.player.tokens
          .where((t) => t.amount > 0)
          .toList();
      expect(
        nonempty.every(
          (t) =>
              t.name == 'Bear' &&
              t.abilities == 'Vigilance' &&
              t.summoningSick == 0,
        ),
        isTrue,
      );
      expect(nonempty.fold(0, (n, t) => n + t.amount), 10);
      expect(fixture.controller.session.players[1].toJson(), otherSeat);
      expect(tester.takeException(), isNull);
      // Existing behavior: the generated Myr can be the target too, or be
      // created alone. Both actions are explicit and the same view stays open.
      final generated = find.byWidgetPredicate(
        (w) =>
            w is ListTile &&
            w.key.toString().contains('utility-transform-preview-'),
      );
      await tap(tester, generated.first);
      expect(ready(), isTrue);
      expect(nonempty.fold(0, (n, t) => n + t.amount), 10);
      await tap(tester, find.text('Create Myr & skip transformation'));
      expect(ready(), isFalse);
      expect(fixture.player.tokens.any((t) => t.name.contains('Myr')), isTrue);
      await tap(tester, generated.first);
      await tap(tester, confirm);
      expect(
        fixture.player.tokens
            .where((t) => t.amount > 0)
            .every((t) => t.name.contains('Myr')),
        isTrue,
      );
      expect(fixture.player.tokens.fold(0, (n, t) => n + t.amount), 12);
      await tap(tester, generated.first);
      await closeUtility(tester);
      expect(fixture.player.tokens.fold(0, (n, t) => n + t.amount), 12);
    });
  }

  for (final (size, textScale) in [
    (const Size(320, 568), 1.0),
    (const Size(402, 874), 1.35),
  ]) {
    testWidgets(
      'compact Brudiclad choices share a row at $size and $textScale',
      (tester) async {
        tester.view.display.size = size;
        tester.view.display.devicePixelRatio = 1;
        addTearDown(tester.view.display.reset);
        final fixture = TableFixture(stateWithTokens([sampleToken()]));
        await fixture.initialize();
        addTearDown(fixture.dispose);
        await fixture.board.addUtility(
          fixture.playerId,
          'brudiclad_telchor_engineer',
        );
        final utility = fixture.player.utilities.last;
        utility.artworkUrl = null;
        utility.configuration['artworkOptions'] = [];
        await showUtility(tester, fixture, utility, size, textScale: textScale);
        final title = find.byKey(const ValueKey('utility-panel-title'));
        expect(tester.widget<Text>(title).data, 'Brudiclad');
        expect(find.text('Choose a token to copy.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('utility-action-preview')),
          findsNothing,
        );
        final confirm = find.byKey(const ValueKey('utility-transform-confirm'));
        final skip = find.byKey(const ValueKey('utility-transform-myr-only'));
        await reachable(tester, skip);
        expect(
          find.descendant(
            of: confirm,
            matching: find.text('Create & transform'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: skip, matching: find.text('just the Myr')),
          findsOneWidget,
        );
        final first = tester.getRect(confirm);
        final second = tester.getRect(skip);
        expect(first.top, second.top);
        expect(first.right, lessThan(second.left));
        expect(first.height, greaterThanOrEqualTo(44));
        expect(second.height, greaterThanOrEqualTo(44));
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        await tap(tester, skip);
        expect(
          fixture.player.tokens.any((t) => t.name.contains('Myr')),
          isTrue,
        );
        expect(fixture.player.tokens.any((t) => t.id == 'source'), isTrue);
        await tap(
          tester,
          find.byKey(const ValueKey('utility-transform-existing-source')),
        );
        expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
        await tap(tester, confirm);
        expect(
          fixture.player.tokens
              .where((t) => t.amount > 0)
              .every((t) => t.name == 'Saproling'),
          isTrue,
        );
        expect(tester.takeException(), isNull);
        await closeUtility(tester);
      },
    );
  }

  testWidgets(
    'large action previews and transformation lists scroll independently',
    (tester) async {
      final fixture = TableFixture(
        stateWithTokens([
          for (var i = 0; i < 40; i++)
            sampleToken(id: 'token-$i', name: 'Creature $i'),
        ]),
      );
      await fixture.initialize();
      addTearDown(fixture.dispose);
      for (final kind in ['rhys_the_redeemed', 'brudiclad_telchor_engineer']) {
        await fixture.board.addUtility(fixture.playerId, kind);
        final utility = fixture.player.utilities.firstWhere(
          (u) => u.kind == kind,
        );
        utility.artworkUrl = null;
        utility.configuration['artworkOptions'] = [];
        await showUtility(tester, fixture, utility, const Size(1133, 744));
        if (kind == 'rhys_the_redeemed') {
          final fixed = find.byKey(const ValueKey('utility-fixed-controls'));
          final outer = tester.state<ScrollableState>(
            find.descendant(of: fixed, matching: find.byType(Scrollable)).first,
          );
          expect(outer.position.viewportDimension, inInclusiveRange(44, 640));
          final preview = find.byKey(const ValueKey('utility-action-preview'));
          final scroll = tester.state<ScrollableState>(
            find
                .descendant(of: preview, matching: find.byType(Scrollable))
                .first,
          );
          expect(scroll.position.maxScrollExtent, greaterThan(0));
          await reachable(
            tester,
            find.text(utility.configuration['actionButtonText'] as String),
          );
        } else {
          final targets = find.byKey(
            const ValueKey('utility-transform-targets'),
          );
          final scroll = tester.state<ScrollableState>(
            find
                .descendant(of: targets, matching: find.byType(Scrollable))
                .first,
          );
          expect(scroll.position.maxScrollExtent, greaterThan(0));
          await reachable(
            tester,
            find.text('Create Myr & skip transformation'),
          );
        }
        await reachable(
          tester,
          find.byKey(const ValueKey('utility-edit-artwork')),
        );
        expect(tester.takeException(), isNull);
        await closeUtility(tester);
      }
    },
  );
}
