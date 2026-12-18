import 'package:doubling_season/models/token_definition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/ui/table_theme.dart';
import 'package:tripling_table/ui/workspace/player_keyboard.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';

import 'support/control_finders.dart';
import 'support/table_fixture.dart';

const _bounds = ValueKey('context-workspace');
const _artURL =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aK7sAAAAASUVORK5CYII=';
const _artist = 'Annabelle Catherine Fitzgerald of the West Coast';

void main() {
  Future<TableFixture> open(
    WidgetTester tester,
    WorkspacePage page, {
    Size size = const Size(402, 874),
    Size? physicalDisplay,
    bool art = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.display.size = physicalDisplay ?? size;
    tester.view.display.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.view.display.reset);
    final token = sampleToken(artworkUrl: art ? _artURL : null);
    if (art) token.artworkOptions.single['artist'] = _artist;
    final fixture = TableFixture(stateWithTokens([token]));
    await fixture.initialize();
    fixture.catalog.loaded = true;
    addTearDown(fixture.dispose);
    if (page == WorkspacePage.tokens) {
      await fixture.catalog.saveCustom(
        TokenDefinition(
          name: 'Artwork Clue',
          pt: '',
          colors: '',
          type: 'Artifact',
          abilities: '',
          popularity: 1,
          artwork: [ArtworkVariant(set: 'TEST', url: _artURL, artist: _artist)],
        ),
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: tableTheme(Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTableWorkspace(
                context,
                fixture.controller,
                catalog: fixture.catalog,
                seatId: fixture.playerId,
                initialPage: page,
                itemId: page == WorkspacePage.tokenArtwork ? token.id : null,
              ),
              child: const Text('Open workspace'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open workspace'));
    await tester.pumpAndSettle();
    return fixture;
  }

  Future<void> closeWorkspace(WidgetTester tester) async {
    final close = byControlLabel('Close workspace').hitTestable();
    if (close.evaluate().isNotEmpty) {
      await tester.tap(close);
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets('Rules uses existing heading slot; stepper works after scroll', (
    tester,
  ) async {
    await open(
      tester,
      WorkspacePage.rules,
      physicalDisplay: const Size(1133, 744),
    );
    final firstStart = tester.getTopLeft(find.text('Token doubler')).dy;
    final panelBefore = tester.getRect(find.byKey(_bounds));
    await tester.tap(byControlLabel('Close workspace'));
    await tester.pumpAndSettle();
    final fixture = await open(tester, WorkspacePage.rules);
    final close = byControlLabel('Close Rules');
    final panel = tester.getRect(find.byKey(_bounds));
    final closeRect = tester.getRect(close);
    final heading = find.text('Your modifier sources');
    final headingBefore = tester.getRect(heading);
    final first = tester.getRect(find.text('Token doubler'));
    expect(closeRect.height, 44);
    expect(closeRect.width, 44);
    expect(closeRect.overlaps(headingBefore.inflate(1)), isFalse);
    expect(panel, panelBefore);
    expect(first.top, closeTo(firstStart, 2));
    final scroll = find.byKey(const ValueKey('phone-rules-scroll'));
    await tester.drag(scroll, const Offset(0, -340));
    await tester.pumpAndSettle();
    expect(tester.getRect(heading), headingBefore);
    expect(tester.getRect(close), closeRect);
    final inc = byControlLabel('Increase Chatterfang').hitTestable();
    if (inc.evaluate().isEmpty) {
      await tester.ensureVisible(find.text('Chatterfang'));
      await tester.pumpAndSettle();
    }
    expect(inc, findsOneWidget);
    expect(tester.getRect(inc).top, greaterThanOrEqualTo(closeRect.bottom));
    await tester.tap(inc);
    await tester.pumpAndSettle();
    expect(fixture.player.rules.single.count, 1);
    expect(find.byKey(_bounds), findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byKey(_bounds), findsNothing);
    expect(tester.takeException(), isNull);
    await closeWorkspace(tester);
  });

  testWidgets('phone artwork keeps thumbnail size and groups direct controls', (
    tester,
  ) async {
    final fixture = await open(
      tester,
      WorkspacePage.tokenArtwork,
      size: const Size(320, 568),
      art: true,
    );
    final thumb = find.byKey(const ValueKey('phone-artwork-thumbnail'));
    final gallery = find.byKey(const ValueKey('phone-artwork-printings'));
    expect(tester.getSize(thumb).height, 160);
    expect(
      tester.getTopLeft(gallery).dx,
      greaterThan(tester.getTopRight(thumb).dx),
    );
    expect(
      tester.getCenter(find.text(_artist)).dx,
      greaterThan(tester.getCenter(thumb).dx),
    );
    expect(
      tester.getCenter(find.text('Full artwork')).dy,
      tester.getCenter(find.text('Fadeout')).dy,
    );
    await tester.tap(gallery);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('artwork-options-scroll')),
      findsOneWidget,
    );
    expect(fixture.token('source').artworkUrl, _artURL);
    await tester.tap(gallery);
    await tester.pumpAndSettle();
    final url = find.text('Use an image URL');
    final remove = find.text('Remove artwork');
    expect(
      tester.getCenter(find.text('Upload and crop')).dy,
      lessThan(tester.getCenter(url).dy),
    );
    await tester.ensureVisible(url);
    await tester.tap(url);
    await tester.pumpAndSettle();
    final field = find.byWidgetPredicate(
      (widget) => widget is PlayerField && widget.label == 'Artwork image URL',
    );
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    expect(field.hitTestable(), findsOneWidget);
    final scroll = find.byType(Scrollable).first;
    if (remove.evaluate().isEmpty) {
      await tester.scrollUntilVisible(remove, 90, scrollable: scroll);
    }
    expect(
      tester.getTopLeft(remove).dy,
      greaterThan(tester.getTopLeft(field).dy),
    );
    expect(fixture.token('source').artworkUrl, _artURL);
    expect(tester.takeException(), isNull);
    await closeWorkspace(tester);
  });

  testWidgets('phone preview names Close and returns focus to its opener', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester, WorkspacePage.tokens);
    final search = find.byWidgetPredicate(
      (widget) =>
          widget is PlayerField && widget.label.startsWith('Search tokens'),
    );
    tester.widget<PlayerField>(search).controller.text = 'Artwork Clue';
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Artwork Clue'));
    await tester.pumpAndSettle();
    final thumb = find.byKey(const ValueKey('phone-create-art-thumbnail'));
    final tapped = find.widgetWithText(SwitchListTile, 'Create tapped');
    await tester.tap(tapped);
    await tester.pumpAndSettle();
    await tester.tap(thumb);
    await tester.pumpAndSettle();
    final close = find.bySemanticsLabel('Close artwork preview');
    expect(close, findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(tester.widget<InkWell>(thumb).focusNode!.hasFocus, isTrue);
    expect(tester.widget<SwitchListTile>(tapped).value, isTrue);
    expect(find.byKey(const ValueKey('creation-token-artwork')), findsNothing);
    expect(tester.takeException(), isNull);
    handle.dispose();
    await closeWorkspace(tester);
  });

  testWidgets('Saved Setups gives the name space on the existing phone row', (
    tester,
  ) async {
    await open(tester, WorkspacePage.presets, size: const Size(320, 568));
    final name = find.byWidgetPredicate(
      (widget) =>
          widget is PlayerField && widget.label == 'Name for the current setup',
    );
    final save = find.widgetWithText(FilledButton, 'Save setup');
    expect(tester.getCenter(name).dy, closeTo(tester.getCenter(save).dy, 8));
    expect(tester.getSize(name).width, greaterThan(120));
    expect(find.text('Save this player’s setup'), findsNothing);
    expect(tester.takeException(), isNull);
    await closeWorkspace(tester);
  });

  testWidgets('tablet Rules keeps its original workspace controls', (
    tester,
  ) async {
    await open(tester, WorkspacePage.rules, size: const Size(1133, 744));
    expect(byControlLabel('Close Rules'), findsNothing);
    expect(byControlLabel('Close workspace'), findsOneWidget);
    expect(find.byKey(const ValueKey('phone-rules-scroll')), findsNothing);
    await closeWorkspace(tester);
  });
}
