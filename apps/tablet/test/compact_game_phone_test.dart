import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/ui/table_theme.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';

import 'support/table_fixture.dart';

const _open = 'Open game tool';

Future<void> openWorkspace(
  WidgetTester tester,
  TableFixture fixture,
  WorkspacePage page, {
  Size size = const Size(402, 874),
  double scale = 1,
  Brightness brightness = Brightness.dark,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.display.size = size;
  tester.view.display.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.view.display.reset);
  fixture.catalog.loaded = true;
  await tester.pumpWidget(
    MaterialApp(
      theme: tableTheme(brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showTableWorkspace(
              context,
              fixture.controller,
              catalog: fixture.catalog,
              initialPage: page,
            ),
            child: const Text(_open),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text(_open));
  await tester.pumpAndSettle();
}

Future<void> tapControl(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      110,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> closeWorkspace(WidgetTester tester) async {
  Navigator.of(tester.element(find.text(_open))).pop();
  await tester.pumpAndSettle();
}

Finder labelled(String label) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == label,
);

void main() {
  testWidgets(
    'phone History names affected seats and Undo uses the same target',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final state = TabletState.initial();
      final people = state.session.players;
      final one = people.firstWhere((player) => player.slot == 0);
      final three = people.firstWhere((player) => player.slot == 2);
      final other = people.firstWhere((player) => player.slot == 1);
      state.profiles.firstWhere((profile) => profile.id == one.seatId).name =
          'Robin';
      state.profiles.firstWhere((profile) => profile.id == three.seatId).name =
          'Robin';
      state.profiles.firstWhere((profile) => profile.id == other.seatId).name =
          'Maya';
      final earlier = DateTime.utc(2026, 12, 15);
      final fixture = TableFixture(state);
      await fixture.initialize();
      addTearDown(fixture.dispose);
      final table = fixture.controller;
      expect(await table.adjustLife(one.id, -1), isTrue);
      expect(
        await table.commit(
          'Shared effect',
          playerId: one.id,
          affectedPlayerIds: [three.id, other.id],
          mutate: (session) {
            session.player(three.id).life -= 2;
            session.player(other.id).life -= 2;
          },
        ),
        isTrue,
      );

      table.session.history.add(
        HistoryEntry(
          id: 'past-entry',
          label: 'Legacy move',
          playerLabel: 'Robin',
          createdAt: earlier,
          updatedAt: earlier,
          affectedPlayerIds: ['no-longer-on-table'],
          commands: [],
          undone: true,
        ),
      );

      await openWorkspace(tester, fixture, WorkspacePage.history);
      expect(find.text('Affects Robin · Seat 3, Maya'), findsOneWidget);
      expect(find.text('Affected: Robin · Seat 3, Maya'), findsOneWidget);
      expect(find.text('Affected: Robin · Seat 1'), findsOneWidget);
      expect(find.text('Affected: Previous player'), findsOneWidget);
      expect(find.text('Undo latest: Shared effect'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Undo latest: Shared effect. Affects Robin · Seat 3, Maya',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Affects Robin · Seat 3, Maya'),
        findsNothing,
      );
      // The store rejects missing IDs, so remove the synthetic legacy row
      // before creating another durable command.
      table.session.history.removeWhere((entry) => entry.id == 'past-entry');
      await tapControl(tester, find.text('Undo latest: Shared effect'));
      expect(table.player(one.id).life, 39);
      expect(table.player(three.id).life, 40);
      expect(table.player(other.id).life, 40);
      await closeWorkspace(tester);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('default phone reset keeps both choices inline and visible', (
    tester,
  ) async {
    final fixture = TableFixture();
    await fixture.initialize();
    addTearDown(fixture.dispose);
    await openWorkspace(tester, fixture, WorkspacePage.reset);
    final keep = find.widgetWithText(OutlinedButton, 'Keep setup');
    final clear = find.widgetWithText(OutlinedButton, 'Clear boards');
    expect(find.text('Affects all seats.'), findsOneWidget);
    expect(
      find.text('Archives first. Keeps appearances and saved setups.'),
      findsOneWidget,
    );
    expect(keep.hitTestable(), findsOneWidget);
    expect(clear.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(keep).dy, tester.getTopLeft(clear).dy);
    expect(tester.getTopLeft(keep).dx, lessThan(tester.getTopLeft(clear).dx));
    await closeWorkspace(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('larger portrait text keeps both reset actions in view', (
    tester,
  ) async {
    final fixture = TableFixture();
    await fixture.initialize();
    addTearDown(fixture.dispose);
    await openWorkspace(tester, fixture, WorkspacePage.reset, scale: 1.3);
    expect(find.text('Keep setup').hitTestable(), findsOneWidget);
    expect(find.text('Clear boards').hitTestable(), findsOneWidget);
    await closeWorkspace(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'short landscape with larger text can choose vacancy and custom life before clearing',
    (tester) async {
      final fixture = TableFixture(stateWithTokens([sampleToken()]));
      await fixture.initialize();
      addTearDown(fixture.dispose);
      final table = fixture.controller;
      final oldMatch = table.session.id;
      await openWorkspace(
        tester,
        fixture,
        WorkspacePage.reset,
        size: const Size(844, 390),
        scale: 2,
      );
      await tapControl(tester, labelled('3 players'));
      await tapControl(tester, labelled('Top right'));
      await tapControl(tester, find.text('Custom').last);
      await tapControl(tester, labelled('Increase starting life'));
      await tapControl(tester, find.text('Clear boards'));
      expect(
        find.text('Reset everything and start a new game?'),
        findsOneWidget,
      );
      await tapControl(tester, find.text('Archive & reset everything'));
      expect(table.session.id, isNot(oldMatch));
      expect(
        table.session.players.map((p) => p.slot),
        unorderedEquals([0, 1, 3]),
      );
      expect(table.session.startingLife, 41);
      expect(
        table.session.players.every((player) => player.tokens.isEmpty),
        isTrue,
      );
      expect(table.state.archives.single.session.id, oldMatch);
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in [Brightness.dark, Brightness.light]) {
    testWidgets('phone wipe styles and existing scope in ${brightness.name}', (
      tester,
    ) async {
      final fixture = TableFixture(stateWithTokens([sampleToken()]));
      await fixture.initialize();
      addTearDown(fixture.dispose);
      await openWorkspace(
        tester,
        fixture,
        WorkspacePage.boardWipes,
        brightness: brightness,
      );
      final zero = find.byKey(const ValueKey('wipe-zero'));
      final remove = find.byKey(const ValueKey('wipe-remove'));
      expect(tester.widget<OutlinedButton>(zero).onPressed, isNull);
      expect(tester.widget<FilledButton>(remove).onPressed, isNull);
      await tapControl(
        tester,
        find.byKey(const ValueKey('wipe-select-wipe_all')),
      );
      final scheme = tableTheme(brightness).colorScheme;
      final zeroStyle = tester.widget<OutlinedButton>(zero).style!;
      final dangerStyle = tester.widget<FilledButton>(remove).style!;
      expect(zeroStyle.backgroundColor!.resolve({}), scheme.primary);
      expect(zeroStyle.foregroundColor!.resolve({}), scheme.onPrimary);
      expect(dangerStyle.backgroundColor!.resolve({}), Colors.transparent);
      expect(dangerStyle.foregroundColor!.resolve({}), scheme.error);
      expect(dangerStyle.side!.resolve({})!.color, scheme.error);
      expect(
        tester.getTopLeft(zero).dy,
        lessThan(tester.getTopLeft(remove).dy),
      );
      await tapControl(tester, remove);
      expect(find.text('Delete all tokens for everyone?'), findsOneWidget);
      expect(
        find.textContaining('Restore the whole wipe from History.'),
        findsOneWidget,
      );
      final finalDelete = find.widgetWithText(FilledButton, 'Delete All');
      expect(
        find.descendant(of: finalDelete, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(finalDelete)
            .style!
            .backgroundColor!
            .resolve({}),
        scheme.errorContainer,
      );
      await tapControl(tester, find.text('Cancel'));
      expect(fixture.token('source').amount, 3);
      await closeWorkspace(tester);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('tablet reset retains its existing labels', (tester) async {
    final fixture = TableFixture();
    await fixture.initialize();
    addTearDown(fixture.dispose);
    await openWorkspace(
      tester,
      fixture,
      WorkspacePage.reset,
      size: const Size(1133, 744),
    );
    expect(find.text('Keep seats'), findsOneWidget);
    expect(find.text('Reset everything'), findsOneWidget);
    expect(find.text('Affects all seats.'), findsNothing);
    await closeWorkspace(tester);
  });
}
