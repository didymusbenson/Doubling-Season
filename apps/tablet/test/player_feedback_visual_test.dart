import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:hive/hive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripling_table/ui/table_screen.dart';
import 'package:tripling_table/ui/table_theme.dart';
import 'package:tripling_table/ui/workspace/table_workspace.dart';
import 'support/control_finders.dart';
import 'support/table_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dir = Platform.environment['TABLET_CAPTURE_DIR'];
  late Directory temp;
  var art =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4//8/AAX+Av4N70a4AAAAAElFTkSuQmCC';
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp("feedback-player-views");
    Hive.init(temp.path);
    await Hive.openBox<String>("tripling_season_tablet_catalog_v1");
    if (dir == null) return;
    await Directory(dir).create(recursive: true);
    final artFile = Platform.environment['TABLET_CAPTURE_ART_FILE'];
    if (artFile != null) {
      art =
          'data:image/jpeg;base64,${base64Encode(await File(artFile).readAsBytes())}';
    }
    await (FontLoader(
      'Mana',
    )..addFont(rootBundle.load('assets/fonts/mana.ttf'))).load();
    for (final font in {
      'sans-serif': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf',
    }.entries) {
      final file = File(
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/${font.value}',
      );
      await (FontLoader(
        font.key,
      )..addFont(file.readAsBytes().then(ByteData.sublistView))).load();
    }
  });
  for (final (size, turns, scale) in [
    (const Size(1133, 744), 0, 1.0),
    (const Size(744, 1133), 1, 1.0),
    (const Size(390, 844), 2, 1.5),
  ]) {
    testWidgets(
      'appearance via counters stays scoped and fits $size/$turns/$scale',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final f = TableFixture();
        await f.initialize();
        f.catalog.loaded = true;
        final player = f.controller.session.players.last;
        await f.controller.setHasPartner(player.id, true);
        final nav = GlobalKey<NavigatorState>();
        const boundary = ValueKey('player-feedback-capture');
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              navigatorKey: nav,
              theme: tableTheme(Brightness.dark),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: TableScreen(controller: f.controller),
            ),
          ),
        );
        await tester.pumpAndSettle();
        showTableWorkspace(
          nav.currentState!.overlay!.context,
          f.controller,
          catalog: f.catalog,
          seatId: player.id,
          quarterTurns: turns,
          initialPage: WorkspacePage.counters,
        );
        await tester.pumpAndSettle();
        Future<void> capture(String name) async {
          if (dir == null) return;
          final box = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(boundary),
          );
          await tester.runAsync(() async {
            final image = await box.toImage();
            try {
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '$dir/$name-${size.width.toInt()}-r$turns.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
            } finally {
              image.dispose();
            }
          });
        }

        if (size.width == 1133) {
          await f.controller.setHasPartner(player.id, false);
          await tester.pumpAndSettle();
          await capture('tax-single');
          await f.controller.setHasPartner(player.id, true);
          await tester.pumpAndSettle();
        }
        await capture('tax');
        await tester.tap(
          find.byKey(const ValueKey('commander-customize-player')),
        );
        await tester.pumpAndSettle();
        await capture('appearance');
        if (size.width == 1133) {
          final surface = tester.getRect(
            find.byKey(const ValueKey('context-workspace')),
          );
          final bottom = tester.getRect(
            find.widgetWithText(Card, 'Seat options'),
          );
          expect(surface.bottom - bottom.bottom, inInclusiveRange(12, 26));
          expect(
            tester.getRect(find.text('Player customization')).center.dx,
            closeTo(surface.center.dx, 1),
          );
          final images = <ImageProvider>{};
          await f.controller.updateState(
            'Test seat artwork',
            (state) =>
                state.profiles
                        .firstWhere((p) => p.id == player.seatId)
                        .artworkUrl =
                    art,
          );
          await tester.pumpAndSettle();
          images.addAll(
            tester.widgetList<Image>(find.byType(Image)).map((i) => i.image),
          );
          final context = tester.element(find.byKey(boundary));
          await tester.runAsync(
            () => Future.wait(images.map((i) => precacheImage(i, context))),
          );
          await tester.pumpAndSettle();
          expect(find.text('Current artwork'), findsOneWidget);
          final remove = find.text('Remove life artwork');
          expect(remove.hitTestable(), findsOneWidget);
          await capture('appearance-art');
          await tester.tap(remove);
          await tester.pumpAndSettle();
          expect(f.controller.profile(player.seatId).artworkUrl, isNull);
        }
        expect(find.text('Has partner'), findsOneWidget);
        expect(byControlLabel('Back').hitTestable(), findsOneWidget);
        expect(byControlLabel('Close workspace').hitTestable(), findsOneWidget);
        final nameField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText == 'Player name',
        );
        await tester.ensureVisible(nameField);
        await tester.tap(nameField);
        await tester.pumpAndSettle();
        final done = find.text('Done').hitTestable();
        expect(
          done,
          findsOneWidget,
          reason: 'Seat-local keyboard must always have a reachable way out.',
        );
        await tester.tap(done);
        await tester.pumpAndSettle();
        expect(find.text('Player customization').hitTestable(), findsOneWidget);
        await tester.tap(byControlLabel('Back'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('commander-workspace')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(byControlLabel('Close workspace'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
        f.dispose();
      },
    );
  }
}
