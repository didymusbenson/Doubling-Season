import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/ui/half_stepper.dart';
import 'package:tripling_table/ui/table_screen.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';

import 'support/control_finders.dart';
import 'support/table_fixture.dart';

void main() {
  late Directory temp;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('tablet-controls-layout');
    Hive.init(temp.path);
    await Hive.openBox<String>('tripling_season_tablet_catalog_v1');
  });
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  for (final width in [1056.0, 1133.0]) {
    testWidgets('four-player landscape trackers have visible names at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 744);
      addTearDown(tester.view.reset);
      final state = TabletState.initial();
      for (final player in state.session.players) {
        player.utilities.clear();
      }
      for (final (slot, kind, name) in [
        (0, UtilityState.prowessKind, 'Prowess'),
        (3, UtilityState.speedKind, 'Speed'),
      ]) {
        state.session.players[slot].utilities.add(
          UtilityState(
            id: kind,
            kind: kind,
            name: name,
            description: 'Hidden condensed help',
            value: kind == UtilityState.speedKind ? 4 : 3,
          ),
        );
      }
      final f = TableFixture(state);
      await f.initialize();
      addTearDown(f.dispose);
      await tester.pumpWidget(
        MaterialApp(home: TableScreen(controller: f.controller)),
      );
      await tester.pumpAndSettle();
      for (final (kind, name, value) in [
        ('prowess', 'Prowess', '3'),
        ('speed', 'Speed', 'Max Speed!'),
      ]) {
        final title = find.descendant(
          of: find.byKey(ValueKey('utility-details-$kind')),
          matching: find.text(name),
        );
        expect(title.hitTestable(), findsOneWidget);
        expect(find.byKey(ValueKey('utility-description-$kind')), findsNothing);
        final step = find.descendant(
          of: find.byKey(ValueKey('$kind-value-surface')),
          matching: find.byType(HalfStepper),
        );
        expect(tester.widget<HalfStepper>(step).value, value);
        expect(tester.getRect(title).overlaps(tester.getRect(step)), isFalse);
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final (size, slot, turns) in [
    (const Size(1133, 744), 3, 0),
    (const Size(1133, 744), 1, 2),
    (const Size(744, 1133), 3, 0),
  ]) {
    testWidgets(
      'appearance groups the partner switch with its seat at $size / $turns',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final f = TableFixture();
        await f.initialize();
        f.catalog.loaded = true;
        addTearDown(f.dispose);
        final player = f.controller.session.players[slot];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showTableWorkspace(
                    context,
                    f.controller,
                    catalog: f.catalog,
                    seatId: player.id,
                    quarterTurns: turns,
                    initialPage: WorkspacePage.player,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final partner = find.widgetWithText(SwitchListTile, 'Has partner');
        final name = find.text('Name & color'), art = find.text('Life artwork');
        final frame = tester.renderObject<RenderBox>(
          find.byKey(const ValueKey('context-workspace')),
        );
        // Compare local coordinates so the same assertion protects upside-down seats.
        Offset local(Finder w) => frame.globalToLocal(tester.getCenter(w));
        final n = local(name), a = local(art), toggle = local(partner);
        expect(toggle.dy, greaterThan(n.dy));
        if ((n.dy - a.dy).abs() < 10) {
          expect(toggle.dx, lessThan(a.dx));
        }
        await tester.ensureVisible(partner);
        await tester.tap(partner);
        await tester.pumpAndSettle();
        expect(f.controller.session.hasPartner(player.id), isTrue);
        expect(f.controller.session.hasPartner(f.playerId), isFalse);
        final track = find.widgetWithText(
          SwitchListTile,
          'Track Summoning Sickness',
        );
        await tester.ensureVisible(track);
        final original = f.controller
            .player(player.id)
            .summoningSicknessEnabled;
        await tester.tap(track);
        await tester.pumpAndSettle();
        expect(
          f.controller.player(player.id).summoningSicknessEnabled,
          !original,
        );
        expect(f.player.summoningSicknessEnabled, original);
        await tester.ensureVisible(find.text('Saved setups'));
        await tester.tap(find.text('Saved setups'));
        await tester.pumpAndSettle();
        await tester.tap(byControlLabel('Back'));
        await tester.pumpAndSettle();
        expect(partner, findsOneWidget);
        await tester.tap(byControlLabel('Close workspace'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('context-workspace')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
