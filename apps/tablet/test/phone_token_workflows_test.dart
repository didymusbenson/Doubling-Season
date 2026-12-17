import 'package:doubling_season/models/token_definition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';

import 'support/control_finders.dart';
import 'support/table_fixture.dart';

final _clue = TokenDefinition(
  name: 'Clue',
  pt: '',
  colors: '',
  type: 'Artifact — Clue',
  abilities: '{2}, Sacrifice this token: Draw a card.',
  popularity: 1,
  artwork: [],
);
final _knight = TokenDefinition(
  name: 'Knight',
  pt: '2/2',
  colors: 'W',
  type: 'Creature — Knight',
  abilities: 'Vigilance',
  popularity: 2,
  artwork: [],
);

void main() {
  Future<TableFixture> open(WidgetTester t, Size size, {int player = 0}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    t.view.display.size = size;
    t.view.display.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(t.view.display.reset);
    final f = TableFixture();
    await f.initialize();
    addTearDown(f.dispose);
    f.catalog.loaded = true;
    await f.catalog.saveCustom(_clue);
    await f.catalog.saveCustom(_knight);
    await f.catalog.favorite(_knight.id);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTableWorkspace(
                context,
                f.controller,
                catalog: f.catalog,
                seatId: f.controller.session.players[player].id,
              ),
              child: const Text('Open tokens'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open tokens'));
    await t.pumpAndSettle();
    return f;
  }

  for (final size in [
    const Size(320, 568),
    const Size(375, 667),
    const Size(844, 390),
  ]) {
    testWidgets('phone Create stays reachable on entry at $size', (t) async {
      final f = await open(t, size, player: 2);
      final clue = find.text('Clue');
      await t.ensureVisible(clue);
      await t.tap(clue);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('phone-create-footer')), findsOneWidget);
      expect(find.text('Create tokens').hitTestable(), findsOneWidget);
      expect(find.textContaining('Seat 3'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Create tokens'));
      await t.pumpAndSettle();
      expect(f.controller.session.players[2].tokens.single.name, 'Clue');
      expect(f.controller.session.players[0].tokens, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'phone browsing destinations are visible and filters stay in All',
    (t) async {
      final f = await open(t, const Size(375, 667));
      expect(
        f.catalog.search('', tab: 'favorites').map((token) => token.name),
        contains('Knight'),
      );
      for (final label in ['All', 'Recent', 'Favorites', 'Custom']) {
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      await t.tap(find.text('Type & color filters'));
      await t.pumpAndSettle();
      final colorless = find.byKey(const ValueKey('token-color-filter-C'));
      await t.ensureVisible(colorless);
      await t.tap(colorless);
      await t.pumpAndSettle();
      expect(find.text('Clear filters'), findsOneWidget);
      await t.drag(
        find.byKey(const PageStorageKey('token-search-results')),
        const Offset(0, 500),
      );
      await t.pumpAndSettle();
      final favorites = find.text('Favorites');
      expect(favorites.hitTestable(), findsOneWidget);
      final chip = find.widgetWithText(ChoiceChip, 'Favorites');
      await t.tap(chip);
      await t.pumpAndSettle();
      expect(t.widget<ChoiceChip>(chip).selected, isTrue);
      expect(find.text('Knight · 2/2'), findsOneWidget);
      expect(find.text('Clue'), findsNothing);
      expect(find.text('Clear filters'), findsNothing);
      final all = find.text('All');
      await t.ensureVisible(all);
      await t.tap(all);
      await t.pumpAndSettle();
      expect(find.text('Clear filters'), findsOneWidget);
      await t.tap(find.text('Clear filters'));
      await t.pumpAndSettle();
      expect(find.text('Knight · 2/2'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(byControlLabel('Close workspace'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('native typing makes room for a reachable token result', (
    t,
  ) async {
    await open(t, const Size(375, 667));
    final search = find.byType(TextField);
    await t.enterText(search, 'Clue');
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    await t.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Clue').hitTestable(), findsOneWidget);
    expect(find.text('Type & color filters'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
