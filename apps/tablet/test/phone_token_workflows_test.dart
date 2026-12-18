import 'dart:io';

import 'package:doubling_season/models/token_definition.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';
import 'package:tripling_table/ui/table_theme.dart';

import 'support/control_finders.dart';
import 'support/table_fixture.dart';

final _clue = TokenDefinition(
  name: 'Clue',
  pt: '',
  colors: '',
  type: 'Artifact — Clue',
  abilities: '{2}, Sacrifice this token: Draw a card.',
  popularity: 1,
  artwork: [
    ArtworkVariant(
      set: 'QA',

      url:
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aK7sAAAAASUVORK5CYII=',
      artist: 'Example Artist',
    ),
  ],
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
  setUpAll(() async {
    final flutter = Platform.environment['FLUTTER_ROOT'];
    if (flutter != null) {
      final font = File(
        '$flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      );
      if (await font.exists()) {
        await (FontLoader(
          'sans-serif',
        )..addFont(font.readAsBytes().then(ByteData.sublistView))).load();
      }
    }
  });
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
        theme: tableTheme(Brightness.dark),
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

  Future<void> showSearchItem(WidgetTester t, Finder item) async {
    final scrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey('token-search-results')),
          matching: find.byType(Scrollable),
        )
        .first;
    if (item.evaluate().isEmpty) {
      await t.scrollUntilVisible(item, 95, scrollable: scrollable);
    } else if (item.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(item);
    }
    await t.pumpAndSettle();
    if (item.hitTestable().evaluate().isEmpty) {
      await t.drag(
        find.byKey(const PageStorageKey('token-search-results')),
        const Offset(0, -100),
      );
      await t.pumpAndSettle();
    }
  }

  Future<void> selectClue(WidgetTester t) async {
    final result = find.widgetWithText(ListTile, 'Clue');
    if (result.hitTestable().evaluate().isEmpty) {
      await t.drag(
        find.byKey(const PageStorageKey('token-search-results')),
        const Offset(0, -125),
      );
      await t.pumpAndSettle();
    }
    await t.tap(result.hitTestable());
    await t.pumpAndSettle();
  }

  for (final size in [
    const Size(320, 568),
    const Size(375, 667),
    const Size(844, 390),
  ]) {
    testWidgets('phone Create stays reachable on entry at $size', (t) async {
      final f = await open(t, size, player: 2);
      await selectClue(t);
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
    'crop thumbnail opens a separate preview and preserves creation',
    (t) async {
      final f = await open(t, const Size(375, 667));
      await selectClue(t);
      final thumbnail = find.byKey(
        const ValueKey('phone-create-art-thumbnail'),
      );
      expect(thumbnail.hitTestable(), findsOneWidget);
      expect(t.getSize(thumbnail).height, inInclusiveRange(44, 56));
      expect(find.text('Create tokens').hitTestable(), findsOneWidget);
      await t.tap(find.text('Create tapped'));
      await t.pumpAndSettle();
      await t.tap(thumbnail);
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('creation-token-artwork')),
        findsOneWidget,
      );
      expect(find.text('Example Artist'), findsOneWidget);
      expect(f.controller.session.players.first.tokens, isEmpty);
      await t.tap(find.byTooltip('Close artwork preview'));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('creation-token-artwork')),
        findsNothing,
      );
      expect(
        find.widgetWithText(SwitchListTile, 'Create tapped'),
        findsOneWidget,
      );
      expect(
        t
            .widget<SwitchListTile>(
              find.widgetWithText(SwitchListTile, 'Create tapped'),
            )
            .value,
        isTrue,
      );
      expect(find.text('Create tokens').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(byControlLabel('Close workspace'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'expanded filters stay grouped below the search and Custom token row',
    (t) async {
      await open(t, const Size(320, 568));
      await t.tap(find.text('Type & color filters'));
      await t.pumpAndSettle();
      final panel = find.byKey(const ValueKey('phone-token-filter-panel'));
      final custom = find.byKey(const ValueKey('custom-token-action'));
      expect(find.text('Type'), findsOneWidget);
      expect(find.text('Color'), findsOneWidget);
      expect(t.getBottomLeft(custom).dy, lessThan(t.getTopLeft(panel).dy));
      final colorless = find.byKey(const ValueKey('token-color-filter-C'));
      await showSearchItem(t, colorless);
      await t.tap(colorless);
      await t.pumpAndSettle();
      final clear = find.text('Clear filters');
      await showSearchItem(t, clear);
      await t.tap(clear);
      await t.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(clear, findsNothing);
      expect(t.takeException(), isNull);
      await t.tap(byControlLabel('Close workspace'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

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
      await showSearchItem(t, colorless);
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
      await showSearchItem(t, find.text('Clear filters'));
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
