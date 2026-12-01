import 'package:flutter_test/flutter_test.dart';

import 'support/table_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const card = '71dc8556-a658-40e1-8a93-6a62af208a28';
  const legacy = 'https://cards.scryfall.io/large/front/7/1/$card.jpg?123';
  const current = 'https://cards.scryfall.io/display/front/7/1/$card.webp?123';
  const otherFace = 'https://cards.scryfall.io/display/back/7/1/$card.webp?123';

  test(
    'Scute can merge an old selection with new format but not another face',
    () async {
      final f = TableFixture(
        stateWithTokens([
          sampleToken(
            id: 'different',
            name: 'Scute Swarm',
            artworkUrl: otherFace,
          ),
          sampleToken(
            id: 'same',
            name: 'Scute Swarm',
            artworkUrl: current,
            amount: 2,
          ),
          sampleToken(name: 'Scute Swarm', artworkUrl: legacy, plusOne: 1),
        ]),
      );
      addTearDown(f.dispose);
      await f.initialize();
      final before = f.player.tokens.map((t) => t.toJson()).toList();
      await f.board.scuteSwarm(f.playerId, 'source');

      expect(f.token('different').amount, 3);
      expect(f.token('same').amount, 10);
      expect(f.token('source').amount, 3);
      expect(f.token('source').artworkUrl, legacy);
      expect(f.token('same').artworkUrl, current);
      expect(await f.controller.undo(), isTrue);
      expect(f.player.tokens.map((t) => t.toJson()).toList(), before);
    },
  );

  test(
    'equivalent format selection avoids a duplicate option and undo stays exact',
    () async {
      final f = TableFixture(
        stateWithTokens([sampleToken(artworkUrl: legacy)]),
      );
      addTearDown(f.dispose);
      await f.initialize();
      final before = f.token('source').toJson();
      await f.board.setArtwork(f.playerId, 'source', current, set: 'TEST');
      final token = f.token('source');
      expect(token.artworkUrl, current);
      expect(token.artworkOptions, hasLength(1));
      expect(token.artworkOptions.single['url'], legacy);
      expect(token.artworkOptions.single['artist'], 'Test artist');
      expect(f.player.artPreferences[token.definitionId], current);
      expect(await f.controller.undo(), isTrue);
      expect(f.token('source').toJson(), before);
    },
  );
}
