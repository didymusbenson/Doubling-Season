import 'support/control_finders.dart';
import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tripling_table/ui/table_artwork.dart';
import 'package:tripling_table/ui/table_modal_frame.dart';
import 'package:tripling_table/ui/table_screen.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/state/table_controller.dart';
import 'package:tripling_table/ui/table_theme.dart';
import 'package:tripling_table/ui/utility_inline_actions.dart';

import 'support/table_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory catalogDirectory;
  setUpAll(() async {
    catalogDirectory = await Directory.systemTemp.createTemp(
      'inline-utilities-',
    );
    Hive.init(catalogDirectory.path);
    await Hive.openBox<String>('tripling_season_tablet_catalog_v1');
  });
  tearDownAll(() async {
    await Hive.close();
    await catalogDirectory.delete(recursive: true);
  });

  Future<(TableFixture, String)> showUtility(
    WidgetTester tester,
    String kind, {
    bool table = true,
    int turns = 0,
    double width = 220,
    int seats = 2,
    bool phone = false,
    bool rotated = false,
    Size size = const Size(1133, 744),
  }) async {
    final state = stateWithTokens([sampleToken(tapped: 0, sick: 0)]);
    state.session.players = state.session.players.take(seats).toList();
    if (rotated) {
      final first = state.session.players.first,
          second = state.session.players[1];
      final slot = first.slot;
      first.slot = second.slot;
      second.slot = slot;
    }
    state.session.players.first.utilities.clear();
    final fixture = TableFixture(state);
    await fixture.initialize();
    if (kind == 'custom_toggle') {
      await fixture.board.createCustomUtility(
        fixture.playerId,
        name: 'Custom toggle',
        toggle: true,
      );
    } else {
      await fixture.board.addUtility(fixture.playerId, kind);
    }
    final utility = fixture.player.utilities.single;
    utility.artworkUrl = null;
    utility.configuration['artworkOptions'] = [];
    await fixture.board.setUtility(fixture.playerId, utility.id, value: 3);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: tableTheme(Brightness.dark),
        home: table
            ? TableScreen(
                controller: fixture.controller,
                enablePhonePresentation: phone,
                compactPlayerOne: phone,
              )
            : Scaffold(
                body: Center(
                  child: SizedBox(
                    width: turns.isOdd ? 500 : width,
                    height: turns.isOdd ? width : 500,
                    child: RotatedBox(
                      quarterTurns: turns,
                      child: AnimatedBuilder(
                        animation: fixture.controller,
                        builder: (context, _) => SingleChildScrollView(
                          child: UtilityInlineActions(
                            board: fixture.board,
                            playerId: fixture.playerId,
                            utility: fixture.player.utilities.single,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      fixture.dispose();
    });
    return (fixture, utility.id);
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final target = find.byKey(ValueKey(key));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final kind in ['storm_count', 'mana_pool', 'custom_toggle']) {
    for (final size in [const Size(1133, 744), const Size(744, 1133)]) {
      testWidgets('$kind header opens without a chevron at $size', (
        tester,
      ) async {
        final (f, id) = await showUtility(tester, kind, seats: 4);
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        await showAdaptiveUtilities(tester, playerId: f.playerId);
        final seat = find.byKey(ValueKey(f.playerId));
        final utility = f.player.utilities.single;
        final header = find.descendant(
          of: seat,
          matching: byControlLabel('${utility.name}, details and actions'),
        );
        expect(header.hitTestable(), findsOneWidget);
        final background = find.descendant(
          of: find.byKey(ValueKey('swipe-utility-$id')),
          matching: find.byType(TableArtworkSurface),
        );
        expect(
          tester.widget<TableArtworkSurface>(background).artworkFit,
          BoxFit.cover,
        );
        final semantics = tester.ensureSemantics();
        expect(
          tester
              .getSemantics(header)
              .getSemanticsData()
              .hasAction(SemanticsAction.tap),
          isTrue,
        );
        semantics.dispose();
        expect(find.byKey(ValueKey('remove-utility-$id')), findsNothing);
        expect(
          find.descendant(
            of: header,
            matching: find.byIcon(Icons.chevron_right),
          ),
          findsNothing,
        );
        final inline = tester.widget<UtilityInlineActions>(
          find.byKey(ValueKey('inline-actions-$id')),
        );
        expect(inline.management, isEmpty);
        if (kind == 'custom_toggle') {
          final switchControl = find.descendant(
            of: seat,
            matching: find.byType(Switch),
          );
          expect(switchControl.hitTestable(), findsOneWidget);
          expect(
            tester.getSize(header).width,
            greaterThan(53),
            reason: 'Keep a readable name width.',
          );
          expect(
            tester.getSize(switchControl).height,
            greaterThanOrEqualTo(44),
          );
          expect(byControlLabel('Increase Custom toggle'), findsNothing);
          await tester.tap(switchControl);
          await tester.pumpAndSettle();
          expect(f.board.utilityActive(f.playerId, id), isTrue);
          expect(find.byType(Dialog), findsNothing);
          await f.controller.undo();
          await tester.pumpAndSettle();
          expect(f.board.utilityActive(f.playerId, id), isFalse);
        }
        await tester.tap(header);
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('utility-detail-$kind')), findsOneWidget);
        await tester.tap(byControlLabel('Close workspace'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final kind in UtilityInlineActions.labels.keys.where(
    (k) => k != 'brudiclad_telchor_engineer',
  )) {
    testWidgets('$kind resolves directly from table, scoped and undoable', (
      tester,
    ) async {
      final (f, id) = await showUtility(tester, kind);
      final before = f.player.toJson();
      final other = f.controller.session.players.last.toJson();
      final history = f.controller.session.history.length;
      await tap(tester, 'utility-action-$id');
      expect(find.byType(Dialog), findsNothing);
      expect(find.byKey(ValueKey('utility-detail-$kind')), findsNothing);
      expect(f.controller.session.history.length, history + 1);
      expect(f.player.toJson(), isNot(equals(before)));
      expect(f.controller.session.players.last.toJson(), equals(other));
      if (kind == 'cathars_crusade') {
        expect(f.token('source').plusOneCounters, 3);
        expect(f.player.utilities.single.value, 0);
      }
      if (kind == 'rhys_the_redeemed') {
        expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 6);
      }
      await f.controller.undo();
      expect(f.player.tokens.map((t) => t.toJson()).toList(), before['tokens']);
      expect(
        f.player.utilities.map((u) => u.toJson()).toList(),
        before['utilities'],
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Crusade quick action preserves count on the board', (
    tester,
  ) async {
    final (f, id) = await showUtility(tester, 'cathars_crusade');
    await tap(tester, 'utility-quick-$id');
    expect(f.token('source').plusOneCounters, 1);
    expect(f.player.utilities.single.value, 3);
    await tap(tester, 'utility-action-$id');
    expect(f.token('source').plusOneCounters, 4);
    expect(f.player.utilities.single.value, 0);
    expect(find.byType(Dialog), findsNothing);
  });

  for (final size in [
    const Size(1133, 744),
    const Size(744, 1133),
    const Size(390, 844),
  ]) {
    final phone = size.width == 390;
    testWidgets(
      'Brudiclad board trigger uses one oriented target modal at $size',
      (tester) async {
        if (phone) {
          tester.view.display.size = size;
          tester.view.display.devicePixelRatio = 1;
          addTearDown(tester.view.display.reset);
        }
        final (f, id) = await showUtility(
          tester,
          'brudiclad_telchor_engineer',
          seats: 4,
          size: size,
          phone: phone,
          rotated: !phone,
        );
        if (!phone) await showAdaptiveUtilities(tester, playerId: f.playerId);
        final initial = f.player.tokens.map((t) => t.toJson()).toList();
        final other = f.controller.session.players.last.toJson();
        await tap(tester, 'utility-action-$id');
        final frame = find.byType(TableModalFrame);
        expect(frame, findsOneWidget);
        expect(
          tester.widget<TableModalFrame>(frame).quarterTurns,
          phone ? 0 : f.controller.session.quarterTurnsFor(f.player),
        );
        expect(find.byKey(ValueKey('utility-targets-$id')), findsNothing);
        final confirm = find.byKey(const ValueKey('utility-transform-confirm'));
        bool ready() => tester.widget<FilledButton>(confirm).onPressed != null;
        expect(ready(), isFalse);
        await tap(tester, 'utility-transform-existing-source');
        expect(ready(), isTrue);
        expect(f.player.tokens.map((t) => t.toJson()).toList(), initial);
        await tester.tap(byControlLabel('Close workspace'));
        await tester.pumpAndSettle();
        expect(f.player.tokens.map((t) => t.toJson()).toList(), initial);
        await tap(tester, 'utility-action-$id');
        expect(
          ready(),
          isFalse,
          reason: 'A canceled draft is not carried forward.',
        );
        await tap(tester, 'utility-transform-existing-source');
        await f.controller.adjustLife(f.playerId, -1);
        await tester.pumpAndSettle();
        expect(ready(), isFalse);
        expect(f.player.tokens.map((t) => t.toJson()).toList(), initial);
        final skip = find.text(
          phone ? 'just the Myr' : 'Create Myr & skip transformation',
        );
        await tester.ensureVisible(skip);
        await tester.tap(skip);
        await tester.pumpAndSettle();
        expect(f.player.tokens.any((t) => t.name.contains('Myr')), isTrue);
        await f.controller.undo();
        await tester.pumpAndSettle();
        await tap(tester, 'utility-transform-existing-source');
        await tap(tester, 'utility-transform-confirm');
        expect(frame, findsOneWidget);
        expect(f.player.tokens.every((t) => t.name == 'Saproling'), isTrue);
        expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 4);
        expect(f.controller.session.players.last.toJson(), other);
        await tester.tap(byControlLabel('Close workspace'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Prowess has one-tap scoped reset in the board and viewer at $size',
      (tester) async {
        final (f, id) = await showUtility(
          tester,
          UtilityState.prowessKind,
          seats: 4,
          size: size,
          phone: phone,
          rotated: !phone,
        );
        if (!phone) await showAdaptiveUtilities(tester, playerId: f.playerId);
        final token = f.token('source').toJson();
        final other = f.controller.session.players.last.toJson();
        final reset = find.byTooltip('Reset prowess');
        await tester.ensureVisible(reset);
        expect(reset.hitTestable(), findsOneWidget);
        if (size.width == 1133) {
          final stepper = find.byKey(ValueKey('$id-value-surface'));
          expect(
            tester.getCenter(reset).dy,
            closeTo(tester.getCenter(stepper).dy, 1),
          );
        }

        await tester.tap(reset);
        await tester.pumpAndSettle();
        expect(f.player.prowessBonus, 0);
        expect(
          TabletState.fromJson(
            jsonMap(jsonDecode(f.repository.encoded)),
          ).session.player(f.playerId).prowessBonus,
          0,
        );
        final history = f.controller.session.history.length;
        await tester.tap(reset);
        await tester.pumpAndSettle();
        expect(f.controller.session.history.length, history);
        await tap(tester, 'utility-details-$id');
        final up = byControlLabel('Increase Value');
        await tester.ensureVisible(up);
        await tester.tap(up);
        await tester.pumpAndSettle();
        expect(f.player.prowessBonus, 1);
        final modalReset = find.descendant(
          of: find.byType(TableModalFrame),
          matching: reset,
        );
        await tester.ensureVisible(modalReset);
        await tester.tap(modalReset);
        await tester.pumpAndSettle();
        expect(f.player.prowessBonus, 0);
        expect(f.token('source').toJson(), token);
        expect(f.controller.session.players.last.toJson(), other);
        await tester.tap(byControlLabel('Close workspace'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Rapid prowess steps and reset preview token P/T, reconcile durable receipts and roll back failure',
    (tester) async {
      final (f, id) = await showUtility(
        tester,
        UtilityState.prowessKind,
        size: const Size(390, 844),
        phone: true,
      );
      final gate = Completer<void>();
      f.repository.saveGate = gate.future;
      final reset = find.byTooltip('Reset prowess');
      final up = byControlLabel('Increase Prowess');
      final surface = find.byKey(ValueKey('$id-value-surface'));
      void shows(int n) {
        expect(
          find.descendant(of: surface, matching: find.text('$n')),
          findsOneWidget,
        );
        expect(find.text('${1 + n}/${1 + n}'), findsOneWidget);
      }

      shows(3);
      await tester.tap(up);
      await tester.pump();
      shows(4);
      await tester.tap(reset);
      await tester.pump();
      shows(0);
      await tester.tap(up);
      await tester.pump();
      shows(1);
      expect(f.player.prowessBonus, 3);
      gate.complete();
      await tester.pumpAndSettle();
      shows(1);
      expect(f.player.prowessBonus, 1);
      final failure = Completer<void>();
      f.repository.saveGate = failure.future;
      f.repository.failSave = true;
      await tester.tap(reset);
      await tester.pump();
      shows(0);
      failure.complete();
      await tester.pumpAndSettle();
      shows(1);
      expect(f.player.prowessBonus, 1);
      expect(find.textContaining('Simulated storage failure'), findsWidgets);
      f.repository.failSave = false;
      await tester.tap(reset);
      await tester.pumpAndSettle();
      shows(0);
      expect(f.player.prowessBonus, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Failed Rhys save reports inline error and permits safe retry', (
    tester,
  ) async {
    final (f, id) = await showUtility(tester, 'rhys_the_redeemed');
    f.repository.failSave = true;
    await tap(tester, 'utility-action-$id');
    expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 3);
    expect(find.byKey(ValueKey('utility-feedback-$id')), findsOneWidget);
    expect(find.textContaining('Simulated storage failure'), findsWidgets);
    f.repository.failSave = false;
    await tap(tester, 'utility-action-$id');
    expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 6);
    await tap(tester, 'utility-action-$id');
    expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 12);
  });

  testWidgets(
    'Utility numeric hold repeats, accelerates and stops on release',
    (tester) async {
      final (f, _) = await showUtility(tester, 'krenko_tin_street');
      final target = byControlLabel('Increase Krenko, Tin Street Kingpin');
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(target));
      for (var i = 0; i < 35; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(f.player.utilities.single.value, greaterThan(20));
      expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 3);
      await gesture.up();
      await tester.pumpAndSettle();
      final stopped = f.player.utilities.single.value;
      await tester.pump(const Duration(seconds: 3));
      expect(f.player.utilities.single.value, stopped);
    },
  );

  testWidgets('Holding action button never repeats Rhys', (tester) async {
    final (f, id) = await showUtility(
      tester,
      'rhys_the_redeemed',
      table: false,
    );
    final button = find.byKey(ValueKey('utility-action-$id'));
    await tester.ensureVisible(button);
    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(seconds: 6));
    expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 3);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 6);
    await tester.pump(const Duration(seconds: 2));
    expect(f.player.tokens.fold<int>(0, (n, t) => n + t.amount), 6);
  });

  for (final label in ['Increase White mana', 'Increase White mana by ten']) {
    testWidgets('Mana hold stops after failed save: $label', (tester) async {
      final state = TabletState.initial();
      state.session.players = state.session.players.take(2).toList();
      final repository = _CountingRepository(state);
      final controller = TableController(repository: repository);
      await controller.initialize();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1133, 744);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: tableTheme(Brightness.dark),
          home: TableScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(byControlLabel('Mana pool, details and actions').first);
      await tester.pumpAndSettle();
      repository.failSave = true;
      repository.attempts = 0;
      final target = byControlLabel(label);

      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(target));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(repository.attempts, 1);
      expect(controller.session.players.first.mana['W'], 0);
      await gesture.up();
      await tester.pump(const Duration(seconds: 2));
      expect(repository.attempts, 1);
      repository.failSave = false;
      for (var i = 0; i < 2; i++) {
        if (byControlLabel('Close workspace').evaluate().isNotEmpty) {
          await tester.tap(byControlLabel('Close workspace'));
          await tester.pumpAndSettle();
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      controller.dispose();
    });
  }

  for (final turns in [0, 1, 2, 3]) {
    testWidgets('Inline buttons fit narrow rotated seat $turns', (
      tester,
    ) async {
      final (f, id) = await showUtility(
        tester,
        'cathars_crusade',
        table: false,
        turns: turns,
        width: 170,
      );
      await tap(tester, 'utility-quick-$id');
      expect(f.token('source').plusOneCounters, 1);
      await tap(tester, 'utility-action-$id');
      expect(f.token('source').plusOneCounters, 4);
      expect(tester.takeException(), isNull);
    });
  }
}

class _CountingRepository extends MemoryTableRepository {
  int attempts = 0;
  _CountingRepository(super.state);
  @override
  Future<void> save(TabletState state) {
    attempts++;
    return super.save(state);
  }
}
