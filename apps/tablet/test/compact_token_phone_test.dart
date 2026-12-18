import 'dart:io';

import 'package:doubling_season/models/token_definition.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/ui/workspace/player_keyboard.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';
import 'package:tripling_table/ui/table_theme.dart';

import 'support/control_finders.dart';
import 'support/table_fixture.dart';

const _screen = Size(320, 568);
const _searchKey = ValueKey('phone-token-search');
const _customActionKey = ValueKey('custom-token-action');
const _exactKey = ValueKey('counter-exact-quantity-control');
const _presetRow = ValueKey('counter-quantity-presets');
Finder _preset(int n) => find.byKey(ValueKey('counter-quantity-preset-$n'));

Future<TableFixture> _show(
  WidgetTester t,
  WorkspacePage page, {
  Size size = _screen,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  t.view.display.size = size;
  t.view.display.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  addTearDown(t.view.display.reset);
  final f = TableFixture(stateWithTokens([sampleToken(plusOne: 2)]));
  await f.initialize();
  addTearDown(f.dispose);
  f.catalog.loaded = true;
  await f.catalog.saveCustom(
    TokenDefinition(
      name: 'Knight',
      pt: '2/2',
      colors: 'W',
      type: 'Creature — Knight',
      abilities: 'Vigilance',
      popularity: 0,
    ),
  );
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
              seatId: f.playerId,
              initialPage: page,
              itemId: page == WorkspacePage.tokens ? null : 'source',
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('Open'));
  await t.pumpAndSettle();
  return f;
}

Future<void> _chooseShield(WidgetTester t) async {
  final search = t.widget<PlayerField>(
    find.byWidgetPredicate(
      (w) => w is PlayerField && w.label.startsWith('Search counters'),
    ),
  );
  search.controller.text = 'shield';
  await t.pumpAndSettle();
  await t.ensureVisible(find.text('Shield'));
  await t.tap(find.text('Shield'));
  await t.pumpAndSettle();
}

Future<void> _close(WidgetTester t) async {
  await t.tap(byControlLabel('Close workspace'));
  await t.pumpAndSettle();
  await t.pumpWidget(const SizedBox.shrink());
}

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
  testWidgets(
    'phone current counter number opens exact entry without a pencil',
    (t) async {
      final fixture = await _show(t, WorkspacePage.tokenCounters);
      final value = byControlLabel('Set +1/+1 to an exact value');
      final plus = byControlLabel('Increase +1/+1');
      final minus = byControlLabel('Decrease +1/+1');
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(value.hitTestable(), findsOneWidget);
      expect(t.getSize(value).width, greaterThanOrEqualTo(44));
      expect(t.getSize(value).height, greaterThanOrEqualTo(44));
      await t.tapAt(t.getRect(plus).centerRight - const Offset(12, 0));
      await t.pumpAndSettle();
      expect(fixture.token('source').plusOneCounters, 3);
      await t.tapAt(t.getRect(minus).centerLeft + const Offset(12, 0));
      await t.pumpAndSettle();
      expect(fixture.token('source').plusOneCounters, 2);

      await t.tap(value);
      await t.pumpAndSettle();
      final field = t.widget<PlayerField>(
        find.byWidgetPredicate(
          (w) => w is PlayerField && w.label == 'Set +1/+1',
        ),
      );
      expect(fixture.token('source').plusOneCounters, 2);
      field.controller.text = '0';
      await t.tap(find.text('Set'));
      await t.pumpAndSettle();
      expect(fixture.token('source').plusOneCounters, 0);
      await _close(t);
    },
  );

  testWidgets('minimum phone keeps Add tokens search and creation inline', (
    t,
  ) async {
    await _show(t, WorkspacePage.tokens);
    final search = find.byKey(_searchKey);
    final custom = find.byKey(_customActionKey);
    final field = find.descendant(of: search, matching: find.byType(TextField));
    final close = byControlLabel('Close workspace');
    final tabs = [
      for (final label in ['All', 'Recent', 'Favorites', 'Custom'])
        find.widgetWithText(ChoiceChip, label),
    ];
    expect(t.getRect(search).right, lessThan(t.getRect(custom).left));
    expect(t.getRect(custom).right, lessThanOrEqualTo(t.getRect(close).left));
    expect(t.getCenter(search).dy, closeTo(t.getCenter(custom).dy, 3));
    for (final target in [search, custom, close]) {
      expect(t.getSize(target).width, greaterThanOrEqualTo(44));
      expect(t.getSize(target).height, greaterThanOrEqualTo(44));
    }
    for (final tab in tabs) {
      expect(tab.hitTestable(), findsOneWidget);
      expect(t.getCenter(tab).dy, closeTo(t.getCenter(tabs.first).dy, 1));
    }
    await t.enterText(field, 'Knight');
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    await t.pumpAndSettle();
    expect(custom.hitTestable(), findsOneWidget);
    final clear = byControlLabel('Clear token search');
    expect(
      t.getRect(clear).left - t.getRect(field).left,
      greaterThanOrEqualTo(44),
    );
    expect(field.hitTestable(at: const Alignment(-.7, 0)), findsOneWidget);
    expect(
      find.widgetWithText(ListTile, 'Knight · 2/2').hitTestable(),
      findsOneWidget,
    );
    expect(find.text('Type & color filters'), findsNothing);
    expect(t.takeException(), isNull);
    await t.tap(custom);
    await t.pumpAndSettle();
    expect(find.byKey(_searchKey), findsNothing);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await _close(t);
  });

  testWidgets('saved empty tabs retain distinct search results state', (
    t,
  ) async {
    final f = await _show(t, WorkspacePage.tokens);
    await t.tap(find.text('Favorites'));
    await t.pumpAndSettle();
    expect(
      find.text('No favorites yet. Tap a star to save a token.'),
      findsOneWidget,
    );
    final search = find.byKey(_searchKey);
    final field = find.descendant(of: search, matching: find.byType(TextField));
    await t.enterText(field, 'something not in the catalog');
    await t.pumpAndSettle();
    expect(find.text('No tokens match your search.'), findsOneWidget);
    expect(find.textContaining('No favorites yet'), findsNothing);
    await t.tap(byControlLabel('Clear token search'));
    await t.pumpAndSettle();
    expect(find.textContaining('No favorites yet'), findsOneWidget);
    await f.catalog.favorite(f.catalog.search('Knight').single.id);
    await t.pumpAndSettle();
    expect(find.text('Knight · 2/2'), findsOneWidget);
    await _close(t);
  });

  testWidgets(
    'counter amount and five full-size shortcuts keep sibling slots',
    (t) async {
      final f = await _show(t, WorkspacePage.tokenCounters);
      await _chooseShield(t);
      expect(byControlLabel('Back'), findsNothing);
      expect(find.text('Back to counters'), findsOneWidget);
      final exact = find.byKey(_exactKey);
      final field = find.descendant(
        of: exact,
        matching: find.byType(TextField),
      );
      final minus = find.byKey(const ValueKey('counter-quantity-minus'));
      final plus = find.byKey(const ValueKey('counter-quantity-plus'));
      final row = find.byKey(_presetRow);
      expect(exact.hitTestable(), findsOneWidget);
      expect(t.getRect(minus).right, lessThanOrEqualTo(t.getRect(field).left));
      expect(t.getRect(field).right, lessThanOrEqualTo(t.getRect(plus).left));
      expect(row.hitTestable(), findsOneWidget);
      for (var n = 1; n <= 5; n++) {
        final button = _preset(n);
        expect(button.hitTestable(), findsOneWidget);
        expect(t.getSize(button).width, greaterThanOrEqualTo(44));
        expect(t.getSize(button).height, greaterThanOrEqualTo(44));
        expect(t.getCenter(button).dy, closeTo(t.getCenter(_preset(1)).dy, 1));
      }
      expect(
        find.descendant(of: _preset(1), matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await t.tap(_preset(5));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).controller?.text, '5');
      expect(
        find.descendant(of: _preset(5), matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await t.tap(plus);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).controller?.text, '6');
      expect(
        find.descendant(of: row, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
      await t.enterText(field, '128');
      await t.tap(minus);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).controller?.text, '127');
      final save = find.text('Add to this stack');
      expect(save.hitTestable(), findsOneWidget);
      expect(find.text('Split & Add to One').hitTestable(), findsOneWidget);
      await t.tap(save);
      await t.pumpAndSettle();
      expect(f.token('source').counters['Shield'], 127);
      expect(t.takeException(), isNull);
      await _close(t);
    },
  );

  testWidgets('counter Back and Close navigate without mutating the stack', (
    t,
  ) async {
    final f = await _show(
      t,
      WorkspacePage.tokenCounters,
      size: const Size(375, 667),
    );
    await _chooseShield(t);
    await t.tap(_preset(4));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Back to counters'), findsNothing);
    expect(find.text('Current counter values'), findsOneWidget);
    expect(byControlLabel('Close workspace'), findsOneWidget);
    expect(f.token('source').counters, isEmpty);
    await _chooseShield(t);
    await t.tap(_preset(3));
    await t.pumpAndSettle();
    await t.tap(find.text('Back to counters'));
    await t.pumpAndSettle();
    expect(find.text('Current counter values'), findsOneWidget);
    expect(f.token('source').counters, isEmpty);
    await _chooseShield(t);
    await _close(t);
    expect(f.token('source').plusOneCounters, 2);
    expect(f.controller.session.history, isEmpty);
  });

  testWidgets('phone delete confirmation keeps scope and loses the checkmark', (
    t,
  ) async {
    final f = await _show(t, WorkspacePage.token, size: const Size(375, 667));
    final action = find.text('Delete stack');
    final scrollable = find
        .descendant(
          of: find.byKey(const ValueKey('context-workspace')),
          matching: find.byType(Scrollable),
        )
        .first;
    await t.scrollUntilVisible(action, 80, scrollable: scrollable);
    await t.pumpAndSettle();
    await t.tap(
      find.widgetWithText(OutlinedButton, 'Delete stack').hitTestable(),
    );
    await t.pumpAndSettle();
    expect(find.text('Delete Saproling?'), findsOneWidget);
    expect(
      find.textContaining('Undo is available in game history.'),
      findsOneWidget,
    );
    final button = find.widgetWithText(FilledButton, 'Delete stack');
    expect(button, findsOneWidget);
    expect(
      find.descendant(of: button, matching: find.byIcon(Icons.check)),
      findsNothing,
    );
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(f.token('source').amount, 3);
    await _close(t);
  });
}
