import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/features/board_service.dart';
import 'package:tripling_table/services/tablet_catalog.dart';
import 'package:tripling_table/state/table_controller.dart';
import 'package:tripling_table/ui/half_stepper.dart';
import 'package:tripling_table/ui/tablet_token_card.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';

import 'support/control_finders.dart';
import 'support/table_fixture.dart';

class _BlockedRepository extends MemoryTableRepository {
  _BlockedRepository(super.state);

  bool blocked = true;
  final writes = <Completer<void>>[];

  @override
  Future<void> save(TabletState state) async {
    if (blocked) {
      final gate = Completer<void>();
      writes.add(gate);
      await gate.future;
    }
    await super.save(state);
  }
}

void main() {
  late _BlockedRepository repository;
  late TableController controller;
  late TabletCatalog catalog;
  late BoardService board;
  late String playerId;
  late Map<String, dynamic> otherBefore;

  PlayerState player() => controller.player(playerId);
  TokenState token() => player().tokens.single;

  Future<void> initialize(WidgetTester tester, TabletState state) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1133, 744);
    addTearDown(tester.view.reset);
    repository = _BlockedRepository(state);
    controller = TableController(repository: repository);
    await controller.initialize();
    playerId = controller.session.players.first.id;
    otherBefore = controller.session.players[1].toJson();
    catalog = TabletCatalog(controller)..loaded = true;
    board = BoardService(controller, catalog);
    addTearDown(() {
      catalog.dispose();
      controller.dispose();
    });
  }

  Future<void> release(
    WidgetTester tester,
    int index, {
    bool fail = false,
  }) async {
    expect(repository.writes, hasLength(index + 1));
    if (fail) {
      repository.writes[index].completeError(StateError('Test write failed'));
    } else {
      repository.writes[index].complete();
    }
    await tester.pump();
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
  }

  for (final turns in [0, 2]) {
    testWidgets(
      'card projects rules, rapid reversal, tap and counters at turns=$turns',
      (tester) async {
        await initialize(
          tester,
          stateWithTokens(
            [sampleToken(amount: 0, tapped: 0, sick: 0, minusOne: 1)],
            modifiers: ['doubling_season'],
          ),
        );
        final original = repository.encoded;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.center,
                child: SizedBox(
                  width: 340,
                  child: ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => RotatedBox(
                      quarterTurns: turns,
                      child: TabletTokenCard(
                        token: token(),
                        player: player(),
                        board: board,
                        playerName: 'Player 1',
                        quarterTurns: turns,
                        expanded: false,
                        onExpand: () {},
                        onOpenDetailed: (_) {},
                        onInputLock: (_) {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final add = find.byKey(const ValueKey('source-quantity-increase'));
        final remove = find.byKey(const ValueKey('source-quantity-decrease'));
        expect(byControlLabel('0 total'), findsOneWidget);
        await tap(tester, add);
        expect(byControlLabel('2 total'), findsOneWidget);
        expect(byControlLabel('2 summoning sick'), findsOneWidget);
        expect(token().amount, 0);
        expect(repository.encoded, original);
        await tap(tester, add);
        await tap(tester, remove);
        await tap(tester, byControlLabel('Tap one; hold to tap all'));
        await tap(tester, byControlLabel('Add +1/+1 counter; hold to add ten'));
        expect(byControlLabel('3 total'), findsOneWidget);
        expect(byControlLabel('1 tapped'), findsOneWidget);
        expect(
          find.text('2/2'),
          findsOneWidget,
          reason: 'Doubled +1/+1 cancels one existing -1/-1.',
        );
        // Failure of the first doubling rolls back its quantity only; other
        // queued gestures are replayed and survive in their original order.
        await release(tester, 0, fail: true);
        expect(byControlLabel('1 total'), findsOneWidget);
        expect(byControlLabel('1 tapped'), findsOneWidget);
        expect(token().amount, 0);
        for (var index = 1; index < 5; index++) {
          await release(tester, index);
          expect(
            byControlLabel('1 total'),
            findsOneWidget,
            reason: 'Acknowledgement must not double-count a pending gesture.',
          );
        }
        await tester.pumpAndSettle();
        expect(token().amount, 1);
        expect(token().tapped, 1);
        expect(token().plusOneCounters, 1);
        expect(token().minusOneCounters, 0);
        expect(controller.session.players[1].toJson(), otherBefore);
        expect(
          (await repository.open()).state.session
              .player(playerId)
              .tokens
              .single
              .toJson(),
          token().toJson(),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'token status rapid adjustments preview coupled statuses at turns=$turns',
      (tester) async {
        await initialize(
          tester,
          stateWithTokens([sampleToken(amount: 6, tapped: 1, sick: 1)]),
        );
        final original = repository.encoded;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showTableWorkspace(
                    context,
                    controller,
                    catalog: catalog,
                    seatId: playerId,
                    initialPage: WorkspacePage.tokenStatus,
                    itemId: 'source',
                    quarterTurns: turns,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        String value(String label) => tester
            .widget<HalfStepper>(
              find.byWidgetPredicate(
                (widget) => widget is HalfStepper && widget.label == label,
              ),
            )
            .value;
        await tap(tester, byControlLabel('Increase Total'));
        await tap(tester, byControlLabel('Increase Total'));
        await tap(tester, byControlLabel('Increase Summoning sick'));
        await tap(tester, byControlLabel('Increase Summoning sick'));
        await tap(tester, byControlLabel('Increase Tapped'));
        expect(value('Total'), '8');
        expect(value('Summoning sick'), '5');
        expect(value('Tapped'), '2');
        expect(token().amount, 6);
        expect(token().summoningSick, 1);
        expect(repository.encoded, original);
        for (var index = 0; index < 5; index++) {
          await release(tester, index);
          expect(value('Total'), '8');
          expect(value('Summoning sick'), '5');
          expect(value('Tapped'), '2');
        }
        expect(token().amount, 8);
        expect(token().summoningSick, 5);
        expect(token().tapped, 2);
        expect(controller.session.players[1].toJson(), otherBefore);
        await tester.tap(byControlLabel('Close workspace'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
