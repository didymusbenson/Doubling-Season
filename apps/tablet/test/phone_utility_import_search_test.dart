import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/ui/support_sheet.dart';
import 'package:tripling_table/ui/workspace/player_keyboard.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';

import 'support/table_fixture.dart';

void main() {
  for (final phone in [true, false]) {
    testWidgets('imported utility search is phone-only (phone=$phone)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = phone
          ? const Size(375, 667)
          : const Size(1133, 744);
      tester.view.display.size = tester.view.physicalSize;
      tester.view.display.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final seed = TabletState.initial();
      seed.session.players.first.utilities.add(
        UtilityState(
          id: 'renamed-life',
          kind: 'life_total',
          name: 'My life dial',
          description: 'Custom description',
          value: 19,
          configuration: {'legacyInteractionVersion': 1},
        ),
      );
      seed.session.players[1].utilities.add(
        UtilityState(id: 'other-life', kind: 'life_total', name: 'Other dial'),
      );
      final f = TableFixture(seed);
      await f.initialize();
      f.catalog.loaded = true;
      final nav = GlobalKey<NavigatorState>();
      addTearDown(() async {
        if (nav.currentState?.canPop() ?? false) {
          nav.currentState!.pop();
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        f.dispose();
      });
      final before = f.repository.encoded;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showTableWorkspace(
                  context,
                  f.controller,
                  catalog: f.catalog,
                  seatId: f.playerId,
                  initialPage: WorkspacePage.utilities,
                ),
                child: const Text('Open utility picker'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open utility picker'));
      await tester.pumpAndSettle();
      if (phone) {
        expect(find.text('Imported settings').hitTestable(), findsOneWidget);
      } else {
        expect(find.text('Imported settings'), findsNothing);
      }
      final search = tester
          .widget<PlayerField>(
            find.byKey(const ValueKey('utility-picker-search')),
          )
          .controller;
      search.text = '  LIFE DIAL ';
      await tester.pumpAndSettle();
      const noMatches = 'No utilities match your search.';
      final mine = find.byKey(const ValueKey('legacy-settings-renamed-life'));
      expect(find.text('Other dial'), findsNothing);
      if (phone) {
        expect(mine.hitTestable(), findsOneWidget);
        expect(find.text('Imported utility'), findsOneWidget);
        expect(find.text(noMatches), findsNothing);
        await tester.tap(mine);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('utility-panel-title')),
          findsOneWidget,
        );
        expect(find.text('My life dial'), findsOneWidget);
        expect(f.player.utilities.last.value, 19);
      } else {
        expect(mine, findsNothing);
        expect(find.text(noMatches), findsOneWidget);
      }
      expect(f.repository.encoded, before, reason: 'Browsing must not write');
      expect(tester.takeException(), isNull);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
    });
  }

  testWidgets('phone Support text stays outside the workspace corner', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 288,
              height: 480,
              child: TableSupportContent(workspacePhone: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final heading = find.byKey(const ValueKey('phone-support-heading'));
    expect(find.text('Support Tripling Table'), findsOneWidget);
    expect(tester.getRect(heading).right, lessThanOrEqualTo(288 - 96));
    expect(tester.takeException(), isNull);
  });
}
