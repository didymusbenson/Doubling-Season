import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/ui/table_presentation.dart';
import 'package:tripling_table/ui/table_screen.dart';
import 'package:tripling_table/ui/workspace/player_keyboard.dart';

import 'support/control_finders.dart';
import 'support/table_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory cache;
  setUp(() async {
    cache = await Directory.systemTemp.createTemp('phone-presentation-');
    Hive.init(cache.path);
  });
  tearDown(() async {
    await Hive.close();
    await cache.delete(recursive: true);
  });

  test(
    'presentation uses physical device size, not a narrow tablet window',
    () {
      bool mode(
        Size display,
        Size window, {
        bool web = false,
        bool preview = false,
      }) => TablePresentation.compact(
        display: display,
        window: window,
        web: web,
        webPhonePreview: preview,
      );
      expect(mode(const Size(390, 844), const Size(390, 844)), isTrue);
      expect(mode(const Size(844, 390), const Size(844, 390)), isTrue);
      expect(mode(const Size(834, 1194), const Size(390, 844)), isFalse);
      expect(mode(const Size(820, 1000), const Size(820, 1000)), isFalse);
      expect(
        mode(const Size(1440, 900), const Size(390, 844), web: true),
        isFalse,
      );
      expect(
        mode(
          const Size(1440, 900),
          const Size(390, 844),
          web: true,
          preview: true,
        ),
        isTrue,
      );
      expect(
        mode(
          const Size(1440, 900),
          const Size(900, 800),
          web: true,
          preview: true,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'fixed Player 1 view has one body and C controls without changing N',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = TabletState.initial();
      final id = state.session.players.first.id;
      state.session.players.first.tokens.add(sampleToken(id: 'phone-token'));
      final f = TableFixture(state);
      await f.initialize();
      addTearDown(f.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: TableScreen(
            controller: f.controller,
            enablePhonePresentation: true,
            compactPlayerOne: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('phone-player-one')), findsOneWidget);
      expect(
        find.byKey(const PageStorageKey('phone-player-one-scroll')),
        findsOneWidget,
      );
      for (final name in ['more', 'utilities', 'add-token']) {
        expect(
          find.byKey(ValueKey('phone-action-$name')).hitTestable(),
          findsOneWidget,
        );
      }
      expect(f.controller.session.players.length, 4);
      final before = f.controller.player(id).life;
      await tester.tap(find.byKey(ValueKey('$id-life-increase')));
      await tester.pumpAndSettle();
      expect(f.controller.player(id).life, before + 1);
      expect(
        f.controller.session.players.skip(1).every((p) => p.life == before),
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('phone-action-more')));
      await tester.pumpAndSettle();
      expect(find.text('Game history & undo'), findsOneWidget);
      expect(find.text('Seat settings'), findsOneWidget);
      expect(find.text('Manage utilities'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('phone-action-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('phone-action-utilities')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('utility-picker-search')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(byControlLabel('Close workspace'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('My seat never changes life and focuses a stable renamed seat', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = TabletState.initial();
    final imported = state.session.players.first;
    final target = state.session.players[2];
    state.profiles.first.name = 'Robin';
    state.profiles[2].name = 'Robin';
    imported.tokens.add(
      sampleToken(id: 'original-stack')..name = 'Existing board',
    );
    target.tokens.add(
      sampleToken(id: 'third-stack')
        ..name = 'Third seat board'
        ..amount = 2
        ..tapped = 2
        ..summoningSick = 1,
    );
    final f = TableFixture(state);
    await f.initialize();
    addTearDown(f.dispose);
    Widget board(Key key) => MaterialApp(
      home: TableScreen(
        key: key,
        controller: f.controller,
        enablePhonePresentation: true,
        compactPlayerOne: true,
      ),
    );
    await tester.pumpWidget(board(const ValueKey(1)));
    await tester.pumpAndSettle();
    expect(find.text('Existing board').hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('phone-my-seat')));
    await tester.pumpAndSettle();
    expect(f.controller.player(imported.id).life, 40);
    expect(find.text('My seat'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('phone-focus-seat-${target.seatId}')));
    await tester.pumpAndSettle();
    expect(f.controller.state.settings[phoneSeatPreference], target.seatId);
    expect(f.controller.session.history, isEmpty);
    expect(find.text('Third seat board').hitTestable(), findsOneWidget);
    expect(find.text('Existing board').hitTestable(), findsNothing);
    expect(f.controller.player(imported.id).tokens.single.id, 'original-stack');
    await tester.tap(
      find.byKey(ValueKey('${target.id}-life-increase')).hitTestable(),
    );
    await tester.pumpAndSettle();
    expect(f.controller.player(target.id).life, 41);
    expect(f.controller.player(imported.id).life, 40);
    await tester.tap(find.byKey(const ValueKey('phone-action-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start turn'));
    await tester.pumpAndSettle();
    expect(find.text('Start turn?'), findsOneWidget);
    expect(f.controller.player(target.id).tokens.single.tapped, 2);
    await tester.tap(find.text('Start turn').hitTestable());
    await tester.pumpAndSettle();
    expect(f.controller.player(target.id).tokens.single.tapped, 0);
    expect(f.controller.player(target.id).tokens.single.summoningSick, 0);
    expect(f.controller.session.history.last.playerId, target.id);
    await tester.pumpWidget(board(const ValueKey(2)));
    await tester.pumpAndSettle();
    expect(find.text('Third seat board').hitTestable(), findsOneWidget);
    await f.controller.resetGame(keepBoard: true, playerCount: 2);
    await tester.pumpAndSettle();
    expect(f.controller.state.settings[phoneSeatPreference], isNull);
    expect(find.text(' · Seat 1').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hide life keeps seat switching, counters and Table tools', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = TableFixture();
    await f.initialize();
    addTearDown(f.dispose);
    final first = f.controller.session.players.first;
    final next = f.controller.session.players[2];
    final history = f.controller.session.history.length;
    final life = f.controller.session.players.map((p) => p.life).toList();
    await tester.pumpWidget(
      MaterialApp(
        home: TableScreen(
          controller: f.controller,
          enablePhonePresentation: true,
          compactPlayerOne: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final seat = find.byKey(const ValueKey('phone-my-seat')).hitTestable();
    final hide = find.byKey(const ValueKey('phone-hide-life-tracker'));
    final tools = find.byKey(const ValueKey('phone-seat-table-tools'));
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    final lifeButton = find.byKey(ValueKey('${first.id}-life-increase'));
    final visibleBoard = find
        .byKey(const PageStorageKey('phone-player-one-scroll'))
        .hitTestable();
    final fullHeight = tester.getSize(visibleBoard).height;
    expect(lifeButton.hitTestable(), findsOneWidget);
    await tap(seat);
    await tap(hide);
    expect(tester.widget<SwitchListTile>(hide).value, isTrue);
    expect(f.controller.state.settings[phoneHideLifePreference], isTrue);
    expect(find.textContaining('life ·'), findsNothing);
    await tap(find.byKey(ValueKey('phone-focus-seat-${next.seatId}')));
    expect(f.controller.state.settings[phoneSeatPreference], next.seatId);
    expect(
      find.byKey(const ValueKey('phone-seat-only-header')).hitTestable(),
      findsOneWidget,
    );
    expect(lifeButton.hitTestable(), findsNothing);
    expect(
      find.byKey(ValueKey('${next.id}-life-increase')).hitTestable(),
      findsNothing,
    );
    expect(tester.getSize(visibleBoard).height, greaterThan(fullHeight + 80));

    await tap(find.byKey(const ValueKey('phone-action-more')));
    await tap(find.text('Damage & counters').hitTestable());
    expect(find.byKey(const ValueKey('commander-workspace')), findsOneWidget);
    await tap(byControlLabel('Close workspace'));

    await tap(seat);
    await tap(tools);
    expect(find.text('New game').hitTestable(), findsOneWidget);
    expect(find.text('Board wipes').hitTestable(), findsOneWidget);
    await tap(byControlLabel('Close workspace'));

    final reopened = await f.repository.open();
    expect(reopened.state.settings[phoneHideLifePreference], isTrue);
    expect(f.controller.session.history.length, history);
    expect(f.controller.session.players.map((p) => p.life).toList(), life);
    await tap(seat);
    await tap(hide);
    expect(tester.widget<SwitchListTile>(hide).value, isFalse);
    await tap(find.byKey(ValueKey('phone-focus-seat-${next.seatId}')));
    expect(
      find.byKey(ValueKey('${next.id}-life-increase')).hitTestable(),
      findsOneWidget,
    );
    expect(f.controller.state.settings[phoneHideLifePreference], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('six-seat small phone can reach both options at larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = TableFixture();
    await f.initialize();
    await f.controller.resetGame(keepBoard: false, playerCount: 6);
    addTearDown(f.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: TableScreen(
          controller: f.controller,
          enablePhonePresentation: true,
          compactPlayerOne: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('phone-my-seat')).hitTestable());
    await tester.pumpAndSettle();
    final scroll = find.descendant(
      of: find.byKey(const ValueKey('phone-seat-list')),
      matching: find.byType(Scrollable),
    );
    final tools = find.byKey(const ValueKey('phone-seat-table-tools'));
    expect(tools.hitTestable(), findsOneWidget);
    final hide = find.byKey(const ValueKey('phone-hide-life-tracker'));
    await tester.scrollUntilVisible(
      hide.hitTestable(),
      120,
      scrollable: scroll,
    );
    await tester.pumpAndSettle();
    expect(hide.hitTestable(), findsOneWidget);
    final sixth = f.controller.session.players.last;
    expect(
      find.byKey(ValueKey('phone-focus-seat-${sixth.seatId}')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('hidden phone life preference does not hide tablet life panels', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1133, 744);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = TabletState.initial();
    state.settings[phoneHideLifePreference] = true;
    final f = TableFixture(state);
    await f.initialize();
    addTearDown(f.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TableScreen(
          controller: f.controller,
          enablePhonePresentation: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final player in f.controller.session.players) {
      expect(
        find.byKey(ValueKey('${player.id}-life-increase')).hitTestable(),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('phone-my-seat')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('posture change closes More and preserves session and board', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = TableFixture();
    await f.initialize();
    addTearDown(f.dispose);
    final session = f.controller.session.id;
    final players = f.controller.session.players.map((p) => p.id).toList();
    bool compact = true;
    late StateSetter change;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            change = setState;
            return TableScreen(
              controller: f.controller,
              enablePhonePresentation: true,
              compactPlayerOne: compact,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('phone-action-more')));
    await tester.pumpAndSettle();
    change(() => compact = false);
    tester.view.physicalSize = const Size(1133, 744);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('phone-more-menu')), findsNothing);
    expect(f.controller.session.id, session);
    expect(f.controller.session.players.map((p) => p.id).toList(), players);
    change(() => compact = true);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('phone-action-more')).hitTestable(),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('phone-more-menu')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('posture keyboard dismissal retains text without committing it', (
    tester,
  ) async {
    final text = TextEditingController(text: 'Unfinished name');
    addTearDown(text.dispose);
    int commits = 0;
    late BuildContext host;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            host = context;
            return const Scaffold(body: SizedBox.expand());
          },
        ),
      ),
    );
    final result = showPlayerKeyboardEditor(
      host,
      title: 'Player 1 token name',
      value: text.text,
      controller: text,
      onChanged: (_) {},
      onCommit: (_) async {
        commits++;
      },
    );
    await tester.pumpAndSettle();
    final close = dismissPlayerKeyboardForPresentationChange();
    await tester.pumpAndSettle();
    await close;
    expect(await result, isFalse);
    expect(commits, 0);
    expect(text.text, 'Unfinished name');
  });
  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('phone content and C pod fit $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final f = TableFixture();
      await f.initialize();
      addTearDown(f.dispose);
      await f.board.addUtility(f.playerId, 'mana_pool');
      await f.board.addUtility(f.playerId, 'storm_count');
      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: boundary,
            child: TableScreen(
              controller: f.controller,
              enablePhonePresentation: true,
              compactPlayerOne: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final name in ['more', 'utilities', 'add-token']) {
        final finder = find.byKey(ValueKey('phone-action-$name'));
        expect(finder.hitTestable(), findsOneWidget);
        final rect = tester.getRect(finder);
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      await tester.tap(find.byKey(const ValueKey('phone-action-more')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final directory = Platform.environment['PHONE_CAPTURE_DIR'];
      if (directory != null) {
        // Rasterization and PNG encoding use engine callbacks. Keep the whole
        // capture outside the widget test's fake-async zone, not just disk I/O.
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage()
                  .timeout(const Duration(seconds: 15));
          try {
            final bytes = await image
                .toByteData(format: ui.ImageByteFormat.png)
                .timeout(const Duration(seconds: 15));
            if (bytes == null) {
              throw StateError('PNG encoding returned no bytes');
            }
            await Directory(directory).create(recursive: true);
            await File(
              '$directory/phone-${size.width.toInt()}x${size.height.toInt()}.png',
            ).writeAsBytes(bytes.buffer.asUint8List());
            await File('$directory/README.txt').writeAsString(
              'LAYOUT-ONLY widget-test captures. Flutter test fonts may render '
              'text as Ahem blocks; these are not production-font visual '
              'acceptance evidence. Use release browser/native screenshots '
              'for typography and final visual review.\n',
            );
          } finally {
            image.dispose();
          }
        });
        expect(tester.takeException(), isNull);
      }
    });
  }
  testWidgets('opening More cancels an already-held token quantity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = TabletState.initial();
    state.session.players.first.tokens.add(sampleToken(id: 'held'));
    final f = TableFixture(state);
    await f.initialize();
    addTearDown(f.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TableScreen(
          controller: f.controller,
          enablePhonePresentation: true,
          compactPlayerOne: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final hold = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('held-quantity-increase'))),
      pointer: 7,
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(
      find.byKey(const ValueKey('phone-action-more')),
      pointer: 99,
    );
    await tester.pump(const Duration(milliseconds: 100));
    final afterOpen = f.token('held').amount;
    await tester.pump(const Duration(seconds: 2));
    expect(f.token('held').amount, afterOpen);
    await hold.up();
    await tester.pumpAndSettle();
    expect(f.token('held').amount, afterOpen);
    final life = f.player.life;
    // Tap the covered header location: the More barrier owns this hit.
    await tester.tapAt(
      tester.getCenter(find.byKey(ValueKey('${f.playerId}-life-increase'))),
    );
    await tester.pumpAndSettle();
    expect(f.player.life, life, reason: 'Header tap dismisses More, not life');
    expect(find.byKey(const ValueKey('phone-more-menu')), findsNothing);
  });

  testWidgets('phone preserves recovery warning and details access', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = TableFixture();
    await f.initialize();
    addTearDown(f.dispose);
    f.controller.recoveryMessage = 'Recovered your previous game';
    await tester.pumpWidget(
      MaterialApp(
        home: TableScreen(
          controller: f.controller,
          enablePhonePresentation: true,
          compactPlayerOne: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recovered your previous game'), findsOneWidget);
    expect(find.text('Details').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('folding cancels a token reorder without changing order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = TabletState.initial();
    state.session.players.first.tokens.addAll([
      sampleToken(id: 'drag-one', name: 'First'),
      sampleToken(id: 'drag-two', name: 'Second'),
    ]);
    final f = TableFixture(state);
    await f.initialize();
    addTearDown(f.dispose);
    bool compact = true;
    late StateSetter change;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            change = setState;
            return TableScreen(
              controller: f.controller,
              enablePhonePresentation: true,
              compactPlayerOne: compact,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final item = find.byKey(const ValueKey('phone-token-drag-one'));
    final drag = await tester.startGesture(
      tester.getTopLeft(item) + const Offset(150, 30),
      pointer: 8,
    );
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveBy(const Offset(0, 120));
    await tester.pump();
    change(() => compact = false);
    tester.view.physicalSize = const Size(1133, 744);
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    expect(f.player.tokens.map((t) => t.id).toList(), ['drag-one', 'drag-two']);
    expect(tester.takeException(), isNull);
  });
}
