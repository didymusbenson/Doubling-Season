import 'package:doubling_season/models/token_definition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/features/board_service.dart';
import 'package:tripling_table/services/tablet_catalog.dart';
import 'package:tripling_table/state/table_controller.dart';

import 'support/table_fixture.dart';

class _CountingRepository extends MemoryTableRepository {
  _CountingRepository(super.state);
  int writes = 0;

  @override
  Future<void> save(TabletState state) {
    writes++;
    return super.save(state);
  }
}

TokenDefinition definition(String name, {String type = 'Artifact'}) =>
    TokenDefinition(
      name: name,
      type: type,
      abilities: '',
      pt: '',
      colors: '',
      popularity: 0,
    );

void main() {
  late _CountingRepository repository;
  late TableController controller;
  late TabletCatalog catalog;
  late BoardService board;
  late String seat;
  final treasure = definition('Treasure');
  final clue = definition('Clue');

  Future<void> open(TabletState state) async {
    repository = _CountingRepository(state);
    controller = TableController(repository: repository);
    catalog = TabletCatalog(controller);
    board = BoardService(controller, catalog);
    await controller.initialize();
    expect(controller.ready, isTrue);
    seat = controller.session.players[2].id;
    addTearDown(catalog.dispose);
    addTearDown(controller.dispose);
  }

  test(
    'one write for new and already-first Recent; undo keeps Recent',
    () async {
      await open(TabletState.initial());
      await board.createToken(seat, treasure);
      expect(repository.writes, 1);
      expect(controller.state.library['recent'], [treasure.id]);
      await board.createToken(seat, treasure, tapped: true);
      expect(repository.writes, 2);
      expect(controller.player(seat).tokens.length, 2);
      expect(controller.session.players.first.tokens, isEmpty);
      var saved = (await repository.open()).state;
      expect(saved.library['recent'], [treasure.id]);
      expect(saved.session.player(seat).tokens.last.tapped, 1);
      expect(saved.session.history.last.playerId, seat);
      expect(await controller.undo(), isTrue);
      saved = (await repository.open()).state;
      expect(
        saved.session.player(seat).tokens,
        isEmpty,
        reason: 'successive creates of the same token are still grouped',
      );
      expect(saved.library['recent'], [treasure.id]);
    },
  );

  test(
    'rapid queued creates keep last selection first and cap Recent',
    () async {
      final previous = List.generate(43, (i) => 'prior-$i');
      await open(
        TabletState.initial()..library['recent'] = [treasure.id, ...previous],
      );
      await Future.wait([
        board.createToken(seat, clue),
        board.createToken(seat, treasure),
      ]);
      final recents = (await repository.open()).state.library['recent'] as List;
      expect(repository.writes, 2);
      expect(recents, [treasure.id, clue.id, ...previous.take(38)]);
      expect(controller.player(seat).tokens.map((t) => t.name), [
        'Clue',
        'Treasure',
      ]);
    },
  );

  test(
    'failed or stale commands publish neither the board nor Recent',
    () async {
      await open(TabletState.initial()..library['recent'] = [clue.id]);
      await expectLater(
        board.createToken(
          seat,
          treasure,
          expectedRevision: controller.session.revision + 1,
        ),
        throwsStateError,
      );
      expect(repository.writes, 0);
      repository.failSave = true;
      await expectLater(board.createToken(seat, treasure), throwsStateError);
      expect(repository.writes, 1);
      expect(controller.player(seat).tokens, isEmpty);
      expect(controller.state.library['recent'], [clue.id]);
      expect((await repository.open()).state.library['recent'], [clue.id]);
      repository.failSave = false;
      await board.createToken(seat, treasure);
      expect(controller.player(seat).tokens.single.name, 'Treasure');
      expect(controller.state.library['recent'], [treasure.id, clue.id]);
    },
  );

  test(
    'bad optional Recent does not fail creation, Ring still bypasses Recent',
    () async {
      await open(
        TabletState.initial()..library['recent'] = 'old malformed preference',
      );
      await board.createToken(seat, treasure);
      expect(repository.writes, 1);
      expect(controller.state.library['recent'], [treasure.id]);
      await board.createToken(
        seat,
        definition('The Ring // The Ring Tempts You', type: 'Emblem'),
      );
      expect(repository.writes, 2);
      expect(controller.state.library['recent'], [treasure.id]);
      expect(controller.player(seat).tokens.single.name, 'Treasure');
      expect(
        controller.player(seat).utilities.any((u) => u.kind == 'the_ring'),
        isTrue,
      );
    },
  );
}
