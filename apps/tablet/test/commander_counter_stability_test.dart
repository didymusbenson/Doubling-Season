import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/services/tablet_catalog.dart';
import 'package:tripling_table/state/table_controller.dart';
import 'package:tripling_table/ui/half_stepper.dart';
import 'package:tripling_table/features/board_service.dart';
import 'package:tripling_table/ui/utility_inline_actions.dart';
import 'package:tripling_table/ui/workspace/player_keyboard.dart';
import 'package:tripling_table/ui/table_theme.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';

import 'support/control_finders.dart';
import 'support/table_fixture.dart';

class _DelayedRepository extends MemoryTableRepository {
  _DelayedRepository([TabletState? state])
    : super(state ?? TabletState.initial());
  bool delay = true;
  VoidCallback? onSaveStart;
  final waits = <Completer<void>>[];

  @override
  Future<void> save(TabletState state) async {
    onSaveStart?.call();
    if (delay) {
      final wait = Completer<void>();
      waits.add(wait);
      await wait.future;
    }
    await super.save(state);
  }
}

void main() {
  const renderer = ValueKey('counter-stability-renderer');
  late _DelayedRepository repository;
  late TableController controller;
  late TabletCatalog catalog;
  late String playerId, sourceId;

  Future<void> open(
    WidgetTester tester,
    Size size,
    int turns, {
    WorkspacePage page = WorkspacePage.commanderDamage,
    bool partners = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final initial = TabletState.initial();
    if (partners) {
      final owner = initial.session.players.last.id;
      initial.session.commanders.addAll([
        CommanderSource(id: 'primary', ownerPlayerId: owner, name: 'Commander'),
        CommanderSource(id: 'partner', ownerPlayerId: owner, name: 'Partner'),
      ]);
      initial.session.players.first.commanderDamage['primary'] = 2;
    }
    repository = _DelayedRepository(initial);
    controller = TableController(repository: repository);
    await controller.initialize();
    catalog = TabletCatalog(controller)..loaded = true;
    playerId = controller.session.players.first.id;
    sourceId = controller.session.commanderTrackingSources.last.id;
    await tester.pumpWidget(
      RepaintBoundary(
        key: renderer,
        child: MaterialApp(
          theme: tableTheme(Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showTableWorkspace(
                  context,
                  controller,
                  catalog: catalog,
                  seatId: playerId,
                  initialPage: page,
                  quarterTurns: turns,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  HalfStepper counter(WidgetTester tester, String name) =>
      tester.widget<HalfStepper>(
        find.byWidgetPredicate(
          (widget) => widget is HalfStepper && widget.label == name,
        ),
      );

  Color? minusColor(WidgetTester tester, String name) => tester
      .widget<Icon>(
        find.descendant(
          of: byControlLabel('Decrease $name'),
          matching: find.byIcon(Icons.remove),
        ),
      )
      .color;

  Future<Uint8List> counterPixels(WidgetTester tester) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(renderer),
    );
    final area = tester.getRect(
      find.byKey(const ValueKey('player-counter-energy')),
    );
    return (await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final bytes = BytesBuilder(copy: false);
      for (var y = area.top.ceil(); y < area.bottom.floor(); y++) {
        final start = (y * image.width + area.left.ceil()) * 4;
        bytes.add(
          raw.buffer.asUint8List(
            start,
            (area.right.floor() - area.left.ceil()) * 4,
          ),
        );
      }
      image.dispose();
      return bytes.takeBytes();
    }))!;
  }

  Future<void> release(
    WidgetTester tester,
    int index, {
    bool fail = false,
  }) async {
    if (fail) {
      repository.waits[index].completeError(StateError('Delayed write failed'));
    } else {
      repository.waits[index].complete();
    }
    await tester.pump();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    repository.delay = false;
    for (final wait in repository.waits) {
      if (!wait.isCompleted) wait.complete();
    }
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 2; attempt++) {
      if (byControlLabel('Close workspace').evaluate().isEmpty) break;
      await tester.tap(byControlLabel('Close workspace'));
      await tester.pumpAndSettle();
    }
    expect(byControlLabel('Close workspace'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    catalog.dispose();
    controller.dispose();
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'inline tax previews rapid taps and reversal without awaiting storage',
    (tester) async {
      await open(
        tester,
        const Size(1133, 744),
        2,
        page: WorkspacePage.counters,
      );
      final sid = controller.session.commanderTrackingSources
          .firstWhere((source) => source.ownerPlayerId == playerId)
          .id;
      final row = find.byKey(ValueKey('commander-tax-$sid'));
      HalfStepper step() => tester.widget<HalfStepper>(row);
      Future<void> tap(bool plus) async {
        await tester.tap(
          byControlLabel(plus ? step().increaseLabel! : step().decreaseLabel!),
        );
        await tester.pump();
      }

      await tap(true);
      await tap(true);
      await tap(false);
      expect(step().value, '+2');
      expect(repository.waits, hasLength(1));
      for (final partial in [0, 1, 2]) {
        await release(tester, partial);
        expect(step().value, '+2');
      }
      expect(
        controller.session.commanderTrackingSources
            .firstWhere((source) => source.id == sid)
            .tax,
        2,
      );
      expect(find.byType(AlertDialog), findsNothing);
      await close(tester);
    },
  );

  testWidgets(
    'new utility keeps the same live switch through a queued reversal and reload',
    (tester) async {
      await open(
        tester,
        const Size(1133, 744),
        0,
        page: WorkspacePage.utilities,
      );
      tester
              .widget<PlayerField>(
                find.byKey(const ValueKey('utility-picker-search')),
              )
              .controller
              .text =
          'the ring';
      await tester.pump();
      final toggle = find.byKey(const ValueKey('utility-toggle-the_ring'));
      final original = tester.element(toggle);
      bool? switchValueAtSaveStart;
      repository.onSaveStart = () =>
          switchValueAtSaveStart ??= tester.widget<Switch>(toggle).value;
      await tester.tap(toggle);
      await tester.pump();
      expect(tester.widget<Switch>(toggle).value, isTrue);
      expect(
        switchValueAtSaveStart,
        isTrue,
        reason:
            'The first frame updates the switch before durable work starts.',
      );
      expect(tester.widget<Switch>(toggle).onChanged, isNotNull);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(
        controller
            .player(playerId)
            .utilities
            .where((u) => u.kind == 'the_ring'),
        isEmpty,
      );
      await tester.tap(toggle);
      await tester.pump();
      expect(tester.widget<Switch>(toggle).value, isFalse);
      await release(tester, 0);
      expect(identical(tester.element(toggle), original), isTrue);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(
        controller
            .player(playerId)
            .utilities
            .singleWhere((u) => u.kind == 'the_ring')
            .visible,
        isTrue,
      );
      await release(tester, 1);
      expect(identical(tester.element(toggle), original), isTrue);
      expect(
        (await repository.open()).state.session
            .player(playerId)
            .utilities
            .singleWhere((u) => u.kind == 'the_ring')
            .visible,
        isFalse,
      );
      await close(tester);
    },
  );

  testWidgets(
    'initiative flips immediately and Customize returns to the rotated recipient',
    (tester) async {
      await open(tester, const Size(1133, 744), 2);
      await tester.tap(byControlLabel('Initiative, Off'));
      await tester.pump();
      expect(byControlLabel('Initiative, On'), findsOneWidget);
      await tester.tap(byControlLabel('Initiative, On'));
      await tester.pump();
      expect(byControlLabel('Initiative, Off'), findsOneWidget);
      await release(tester, 0);
      expect(byControlLabel('Initiative, Off'), findsOneWidget);
      await release(tester, 1);
      await tester.tap(
        find.byKey(const ValueKey('commander-customize-player')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Player name'), findsWidgets);
      await tester.tap(byControlLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.textContaining('· 40 life'), findsOneWidget);
      await close(tester);
    },
  );

  for (final kind in ['krenko_tin_street', 'cathars_crusade']) {
    testWidgets(
      '$kind resolves against earlier, never later, delayed steppers',
      (tester) async {
        final state = stateWithTokens([sampleToken(tapped: 0, sick: 0)]);
        const utilityId = 'queued-action';
        state.session.players.first.utilities = [
          UtilityState(id: utilityId, kind: kind, name: 'Action'),
        ];
        repository = _DelayedRepository(state);
        controller = TableController(repository: repository);
        await controller.initialize();
        playerId = controller.session.players.first.id;
        catalog = TabletCatalog(controller)..loaded = true;
        final board = BoardService(controller, catalog);
        int amount() => kind == 'cathars_crusade'
            ? controller.player(playerId).tokens.first.plusOneCounters
            : controller
                  .player(playerId)
                  .tokens
                  .where((t) => t.name == 'Goblin')
                  .fold(0, (sum, t) => sum + t.amount);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AnimatedBuilder(
                animation: controller,
                builder: (context, _) => Column(
                  children: [
                    TextButton(
                      onPressed: () =>
                          board.adjustUtility(playerId, utilityId, 1),
                      child: const Text('Step'),
                    ),
                    UtilityInlineActions(
                      board: board,
                      playerId: playerId,
                      utility: controller.player(playerId).utilities.single,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        final action = find.byKey(const ValueKey('utility-action-$utilityId'));
        await tester.tap(find.text('Step'));
        await tester.pump();
        await tester.tap(action);
        await tester.pump();
        await tester.tap(action);
        await tester.pump(); // An in-flight action is not fired twice.
        await tester.tap(find.text('Step'));
        await tester.pump();
        expect(find.text('No tokens to create.'), findsNothing);
        expect(find.text('No pending triggers.'), findsNothing);
        expect(amount(), 0);
        await release(tester, 0);
        await release(tester, 1);
        expect(amount(), 1);
        await release(tester, 2);
        await tester.tap(action);
        await tester.pump();
        await release(tester, 3);
        expect(amount(), kind == 'cathars_crusade' ? 2 : 3);
        expect(repository.waits, hasLength(4));
        await tester.pumpWidget(const SizedBox.shrink());
        catalog.dispose();
        controller.dispose();
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final turns in [0, 2]) {
    testWidgets(
      'partner gesture deltas are independent, signed, reconciled and expire: $turns',
      (tester) async {
        await open(tester, const Size(1133, 744), turns, partners: true);
        final energyBefore = counter(tester, 'energy');
        final initialCommands = controller.session.history.length;
        String? valueAtSaveStart;
        HalfStepper source(String id) => tester.widget<HalfStepper>(
          find.descendant(
            of: find.byKey(ValueKey('commander-tracker-$id')),
            matching: find.byType(HalfStepper),
          ),
        );
        String? delta(String id) {
          final finder = find.descendant(
            of: find.byKey(ValueKey('$id-damage-delta')),
            matching: find.byType(Text),
          );
          return finder.evaluate().isEmpty
              ? null
              : tester.widget<Text>(finder).data;
        }

        Future<void> tap(String id, bool up) async {
          await tester.tap(
            find.byKey(
              ValueKey('commander-${up ? 'increase' : 'decrease'}-$id'),
            ),
          );
          await tester.pump();
        }

        repository.onSaveStart = () =>
            valueAtSaveStart ??= source('primary').value;
        final otherSourceBefore = source('partner');
        await tap('primary', false);
        expect(
          valueAtSaveStart,
          '1',
          reason:
              'Source UI must already have rendered when persistence starts.',
        );
        expect(source('partner'), same(otherSourceBefore));
        expect(counter(tester, 'energy'), same(energyBefore));
        expect(delta('primary'), '-1');
        expect(delta('partner'), isNull);
        expect(find.textContaining('· 41 life'), findsOneWidget);
        // Hold for a clamped -5, not another -5 of actual loss. A blocked write
        // must not create additional repeats after the finger is released.
        final held = await tester.startGesture(
          tester.getCenter(
            find.byKey(const ValueKey('commander-decrease-primary')),
          ),
        );
        await tester.pump(const Duration(milliseconds: 550));
        await tester.pump();
        await held.up();
        await tester.pump();
        expect(source('primary').value, '0');
        expect(delta('primary'), '-2');
        await tap('partner', true);
        expect(delta('partner'), '+1');
        await tap('primary', true);
        expect(delta('primary'), '-1');
        expect(find.textContaining('· 40 life'), findsOneWidget);
        // First tap fails. Rebase the held correction on the durable 2, leaving
        // its effective -2 and the final +1. The partner's change is unaffected.
        await release(tester, 0, fail: true);
        expect(delta('primary'), '-1');
        expect(delta('partner'), '+1');
        await release(tester, 1);
        await release(tester, 2);
        await release(tester, 3);
        expect(controller.player(playerId).commanderDamage, {
          'primary': 1,
          'partner': 1,
        });
        expect(controller.player(playerId).life, 40);
        expect(
          controller.session.history
              .skip(initialCommands)
              .expand((e) => e.commands)
              .map((c) => c.delta),
          [-2, 1, 1],
        );
        expect(delta('primary'), '-1');
        expect(delta('partner'), '+1');
        await tester.pump(
          TableController.groupingWindow + const Duration(milliseconds: 10),
        );
        expect(delta('primary'), isNull);
        expect(delta('partner'), isNull);
        expect(source('primary').value, '1');
        await close(tester);
      },
    );
  }

  for (final layout in [
    (const Size(390, 844), 0),
    (const Size(1133, 744), 0),
    (const Size(1133, 744), 2),
  ]) {
    testWidgets(
      'commander writes keep zero-counter ink and controls stable at $layout',
      (tester) async {
        await open(tester, layout.$1, layout.$2);
        final beforePixels = await counterPixels(tester);
        final beforeColor = minusColor(tester, 'energy');
        final rect = tester.getRect(
          find.byKey(const ValueKey('player-counter-energy')),
        );
        final stored = repository.encoded;
        await tester.tap(find.byKey(ValueKey('commander-increase-$sourceId')));
        await tester.pump();
        expect(repository.waits, hasLength(1));
        expect(controller.player(playerId).life, 40);
        expect(find.textContaining('· 39 life'), findsOneWidget);
        expect(
          tester
              .widget<HalfStepper>(
                find.descendant(
                  of: find.byKey(ValueKey('commander-tracker-$sourceId')),
                  matching: find.byType(HalfStepper),
                ),
              )
              .value,
          '1',
        );
        for (final elapsed in [16, 80, 300]) {
          await tester.pump(Duration(milliseconds: elapsed));
          for (final name in ['energy', 'poison', 'experience', 'radiation']) {
            expect(
              counter(tester, name).onDecrease,
              isNull,
              reason: 'An unrelated commander write cannot enable $name.',
            );
            expect(counter(tester, name).value, '0');
          }
          expect(minusColor(tester, 'energy'), beforeColor);
          expect(
            tester.getRect(find.byKey(const ValueKey('player-counter-energy'))),
            rect,
          );
          expect(await counterPixels(tester), beforePixels);
          expect(repository.encoded, stored);
        }
        await release(tester, 0);
        await tester.pumpAndSettle();
        expect(controller.player(playerId).commanderDamage[sourceId], 1);
        expect(controller.player(playerId).life, 39);
        expect(minusColor(tester, 'energy'), beforeColor);
        expect(await counterPixels(tester), beforePixels);
        await close(tester);
      },
    );

    testWidgets(
      'only the pending counter allows a queued zero reversal at $layout',
      (tester) async {
        await open(tester, layout.$1, layout.$2);
        await tester.tap(byControlLabel('Increase energy'));
        await tester.pump();
        expect(counter(tester, 'energy').value, '1');
        expect(counter(tester, 'energy').onDecrease, isNotNull);
        expect(counter(tester, 'poison').onDecrease, isNull);
        await tester.tap(byControlLabel('Decrease energy'));
        await tester.pump();
        expect(counter(tester, 'energy').value, '0');
        await release(tester, 0);
        expect(counter(tester, 'energy').value, '0');
        expect(controller.player(playerId).counters['energy'], 1);
        await release(tester, 1);
        await tester.pumpAndSettle();
        expect(controller.player(playerId).counters['energy'], 0);
        expect(counter(tester, 'energy').onDecrease, isNull);
        expect(counter(tester, 'poison').onDecrease, isNull);
        expect(controller.player(playerId).life, 40);
        expect(controller.player(playerId).commanderDamage, isEmpty);
        await close(tester);
      },
    );

    testWidgets(
      'a failed counter clears its pending affordance independently at $layout',
      (tester) async {
        await open(tester, layout.$1, layout.$2);
        final stored = repository.encoded;
        await tester.tap(byControlLabel('Increase energy'));
        await tester.pump();
        await tester.tap(byControlLabel('Increase poison'));
        await tester.pump();
        expect(counter(tester, 'energy').value, '1');
        expect(counter(tester, 'poison').value, '1');
        await release(tester, 0, fail: true);
        expect(counter(tester, 'energy').value, '0');
        expect(counter(tester, 'poison').value, '1');
        expect(counter(tester, 'energy').onDecrease, isNull);
        expect(counter(tester, 'poison').onDecrease, isNotNull);
        expect(counter(tester, 'radiation').onDecrease, isNull);
        expect(repository.encoded, stored);
        await release(tester, 1);
        await tester.pumpAndSettle();
        expect(controller.player(playerId).counters['energy'], 0);
        expect(controller.player(playerId).counters['poison'], 1);
        expect(counter(tester, 'energy').onDecrease, isNull);
        expect(
          find.textContaining('Some changes were not saved.'),
          findsOneWidget,
        );
        await close(tester);
      },
    );
  }
}
