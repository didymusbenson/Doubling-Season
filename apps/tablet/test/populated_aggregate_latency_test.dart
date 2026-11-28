import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/state/table_controller.dart';
import 'package:tripling_table/storage/table_repository.dart';

import 'support/table_fixture.dart';

// A representative, synthetic table. Does not use a real player's game.
TabletState populatedTable() {
  final state = TabletState.initial();
  for (final player in state.session.players) {
    player.tokens.addAll(
      List.generate(12, (i) => sampleToken(id: '${player.id}-token-$i')),
    );
  }
  final game = state.session;
  for (var i = 0; i < 216; i++) {
    final id = 'receipt-$i';
    game.revision++;
    game.completedCommandIds.add(id);
    final player = game.players[i % game.players.length];
    final now = DateTime.utc(2026, 1, 1).add(Duration(seconds: i));
    game.history.add(
      HistoryEntry(
        id: 'entry-$i',
        label: 'Token change',
        playerId: player.id,
        affectedPlayerIds: [player.id],
        createdAt: now,
        updatedAt: now,
        commands: [
          HistoryCommand(
            id: id,
            label: 'Token change',
            revision: game.revision,
            at: now,
            delta: 1,
            changes: [
              HistoryChange(
                path: ['session', 'players', '@id:${player.id}', 'tokens'],
                before: player.tokens.take(4).map((t) => t.toJson()).toList(),
                after: player.tokens.take(5).map((t) => t.toJson()).toList(),
              ),
            ],
          ),
        ],
      ),
    );
  }
  for (var i = 0; i < 3; i++) {
    state.archives.add(
      GameArchive(
        id: 'archive-$i',
        label: 'Archived fixture',
        savedAt: DateTime.utc(2026, 1, 1),
        session: game.copy(),
      ),
    );
  }
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('detached aggregate preserves full history and extension payloads', () {
    final state = populatedTable();
    state.settings['future'] = {
      'value': [
        1,
        true,
        null,
        {'flag': 2.0},
      ],
    };
    final original = jsonDecode(jsonEncode(state.toJson()));
    final copy = state.copy();
    expect(copy.toJson(), original);
    (copy.session.history.first.commands.first.changes.first.before as List)
            .first['name'] =
        'changed active history';
    (copy
                    .archives
                    .first
                    .session
                    .history
                    .first
                    .commands
                    .first
                    .changes
                    .first
                    .after
                as List)
            .first['name'] =
        'changed archived history';
    copy.session.history.first.commands.first.changes.first.path[0] =
        'profiles';
    (copy.settings['future']['value'] as List).clear();
    copy.session.completedCommandIds.clear();
    expect(state.toJson(), original);
  });

  test('failed drafts cannot modify live or archived history', () async {
    final fixture = TableFixture(populatedTable());
    addTearDown(fixture.dispose);
    await fixture.initialize();
    final before = fixture.repository.encoded;
    fixture.repository.failSave = true;
    expect(
      await fixture.controller.updateState('Fail draft', (draft) {
        final active = draft.session.history.first.commands.first.changes.first;
        final archived = draft
            .archives
            .first
            .session
            .history
            .first
            .commands
            .first
            .changes
            .first;
        (active.before as List).first['name'] = 'failed mutation';
        (archived.after as List).first['name'] = 'failed archive mutation';
      }),
      isFalse,
    );
    expect(fixture.repository.encoded, before);
    expect(fixture.controller.state.toJson(), jsonDecode(before));
  });

  test('checked publish rejects non-JSON extension data', () async {
    final fixture = TableFixture();
    addTearDown(fixture.dispose);
    await fixture.initialize();
    final before = fixture.repository.encoded;
    expect(
      await fixture.controller.updateState('Invalid extension', (draft) {
        draft.settings['invalid'] = double.infinity;
      }),
      isFalse,
    );
    expect(fixture.repository.encoded, before);
    expect(fixture.controller.state.toJson(), jsonDecode(before));
  });

  test(
    'native repository timer and round-trip diagnostic',
    () async {
      final directory = await Directory.systemTemp.createTemp('native-codec-');
      addTearDown(() async {
        await Hive.close();
        await directory.delete(recursive: true);
      });
      Hive.init(directory.path);
      final repository = TableRepository.forTesting(
        openBox: Hive.openBox<String>,
      );
      await repository.open();
      await repository.save(populatedTable());
      final controller = TableController(repository: repository);
      addTearDown(controller.dispose);
      await controller.initialize();
      final player = controller.session.players.first.id;
      final durations = <int>[], gaps = <int>[];
      final watch = Stopwatch()..start();
      var previous = watch.elapsedMicroseconds;
      final timer = Timer.periodic(const Duration(milliseconds: 1), (_) {
        final now = watch.elapsedMicroseconds;
        gaps.add(now - previous);
        previous = now;
      });
      try {
        for (var i = 0; i < 6; i++) {
          final start = watch.elapsedMicroseconds;
          expect(
            await controller.adjustPlayerCounter(player, 'energy', 1),
            isTrue,
          );
          durations.add(watch.elapsedMicroseconds - start);
        }
      } finally {
        timer.cancel();
      }
      durations.sort();
      gaps.sort();
      // ignore: avoid_print
      print(
        jsonEncode({
          'kind': 'native_hive_mac_host',
          'medianCommandRoundtripUs': durations[durations.length ~/ 2],
          'timerGapP95Us': gaps[(gaps.length * .95).floor()],
          'timerGapMaxUs': gaps.last,
          'timerTicks': gaps.length,
        }),
      );
      final reopened = await repository.open();
      expect(reopened.state.toJson(), controller.state.toJson());
      expect(reopened.state.session.player(player).counters['energy'], 6);
      expect(
        reopened.state.session.history.expand((entry) => entry.commands).length,
        222,
      );
    },
    skip: !const bool.fromEnvironment('TABLE_LATENCY_DIAGNOSTICS'),
  );

  test(
    'populated aggregate diagnostic',
    () async {
      final state = populatedTable();
      final fixture = TableFixture(state);
      addTearDown(fixture.dispose);
      await fixture.initialize();
      final copy = <int>[], encode = <int>[], commands = <int>[];
      for (var i = 0; i < 12; i++) {
        final watch = Stopwatch()..start();
        final detached = fixture.controller.state.copy();
        copy.add(watch.elapsedMicroseconds);
        watch.reset();
        TableRepository.encodeGeneration(detached, sequence: 1);
        encode.add(watch.elapsedMicroseconds);
        watch.reset();
        expect(
          await fixture.controller.adjustPlayerCounter(
            fixture.playerId,
            'energy',
            1,
          ),
          isTrue,
        );
        commands.add(watch.elapsedMicroseconds);
      }
      int median(List<int> a) => (a..sort())[a.length ~/ 2];
      // ignore: avoid_print
      print(
        jsonEncode({
          'sizeBytes': utf8.encode(fixture.repository.encoded).length,
          'copyMedianUs': median(copy),
          'codecMedianUs': median(encode),
          'memoryCommandMedianUs': median(commands),
        }),
      );
    },
    skip: !const bool.fromEnvironment('TABLE_LATENCY_DIAGNOSTICS'),
  );
}
