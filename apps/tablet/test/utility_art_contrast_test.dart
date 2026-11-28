import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/ui/table_screen.dart';
import 'package:tripling_table/ui/table_theme.dart';

import 'support/table_fixture.dart';

void main() {
  // Optional actual card crops can be supplied for manual screenshot inspection.
  final evidence = Platform.environment['UTILITY_QA_DIR'];
  late Directory temp;
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('utility-art-contrast');
    Hive.init(temp.path);
    await Hive.openBox<String>('tripling_season_tablet_catalog_v1');
    var sdk = Directory(
      Platform.environment['FLUTTER_ROOT'] ??
          File(Platform.resolvedExecutable).parent.path,
    );
    while (!Directory(
          '${sdk.path}/bin/cache/artifacts/material_fonts',
        ).existsSync() &&
        sdk.parent.path != sdk.path) {
      sdk = sdk.parent;
    }
    for (final font in {
      'sans-serif': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(font.key)..addFont(
            File(
              '${sdk.path}/bin/cache/artifacts/material_fonts/${font.value}',
            ).readAsBytes().then(ByteData.sublistView),
          ))
          .load();
    }
  });

  for (final surface in [
    'white',
    'black',
    'stripes',
    if (evidence != null) 'art',
  ]) {
    testWidgets('4-player landscape utility ink on $surface artwork', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1133, 744);
      addTearDown(tester.view.reset);
      final Uint8List solid = (await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawColor(
          surface == 'black' ? Colors.black : Colors.white,
          BlendMode.src,
        );
        if (surface == 'stripes') {
          for (var x = 0; x < 8; x += 2) {
            canvas.drawRect(
              Rect.fromLTWH(x.toDouble(), 0, 1, 8),
              Paint()..color = x % 4 == 0 ? Colors.black : Colors.amber,
            );
          }
        }
        final picture = recorder.endRecording();
        final image = await picture.toImage(8, 8);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        return data!.buffer.asUint8List();
      }))!;
      String source(String name) => surface == 'art'
          ? 'data:image/jpeg;base64,${base64Encode(File('$evidence/$name.jpg').readAsBytesSync())}'
          : 'data:image/png;base64,${base64Encode(solid)}';
      final state = TabletState.initial();
      for (final p in state.session.players) {
        p.utilities.clear();
      }
      state.session.players[0].utilities.add(
        UtilityState(
          id: 'r',
          kind: 'the_ring',
          name: 'The Ring',
          value: 2,
          artworkUrl: source('ring'),
          configuration: {'actionOnly': true},
        ),
      );
      state.session.players[3].utilities.add(
        UtilityState(
          id: 's',
          kind: 'storm_count',
          name: 'Storm',
          description: 'Count the spells cast this turn.',
          artworkUrl: source('storm'),
        ),
      );
      final f = TableFixture(state);
      await f.initialize();
      addTearDown(f.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: tableTheme(Brightness.dark),
          builder: (context, child) =>
              RepaintBoundary(key: const ValueKey('capture'), child: child!),
          home: TableScreen(controller: f.controller),
        ),
      );
      await tester.pumpAndSettle();
      // Synthetic widget time alone does not complete native image decoding.
      final providers = tester
          .widgetList<Image>(find.byType(Image))
          .map((i) => i.image)
          .toSet();
      final context = tester.element(find.byType(TableScreen));
      await tester.runAsync(() async {
        for (final provider in providers) {
          await precacheImage(provider, context);
        }
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final capture = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('capture')),
      );
      Future<ByteData> capturePixels({bool save = false}) async {
        final image = await capture.toImage();
        final raw = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        if (save && evidence != null) {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          File(
            '$evidence/after-$surface.png',
          ).writeAsBytesSync(png.buffer.asUint8List());
        }
        image.dispose();
        return raw;
      }

      final painted = (await tester.runAsync(() => capturePixels(save: true)))!;
      final regions = <String, Rect>{};
      // Repaint just the glyphs transparent, retaining identical wraps,
      // art, scrims and clipping. Sampling the actual backdrop under each
      // glyph avoids a false pass from a nearby dark part of the image.
      for (final entry in {
        'ring title': find.text('The Ring'),
        'ring ability 1': find.byKey(const ValueKey('ring-active-ability-r-0')),
        'ring ability 2': find.byKey(const ValueKey('ring-active-ability-r-1')),
        'storm title': find.text('Storm'),
        'storm description': find.byKey(
          const ValueKey('utility-description-s'),
        ),
      }.entries) {
        regions[entry.key] = tester.getRect(entry.value);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: entry.value, matching: find.byType(RichText)),
        );
        paragraph.text = _transparent(paragraph.text as TextSpan);
      }
      await tester.pump();
      final behind = (await tester.runAsync(capturePixels))!;
      for (final entry in regions.entries) {
        var worst = double.infinity, opaqueGlyphPixels = 0;
        final rect = entry.value.intersect(
          Offset.zero & tester.view.physicalSize,
        );
        for (var y = rect.top.ceil(); y < rect.bottom.floor(); y++) {
          for (var x = rect.left.ceil(); x < rect.right.floor(); x++) {
            final offset = (1133 * y + x) * 4;
            final ink = _luminance(painted, offset);
            // Exclude antialiased edges, as for WCAG text.
            if (ink < .97) continue;
            final bg = _luminance(behind, offset);
            if ((ink - bg).abs() < .001) continue; // outside the rendered glyph
            worst = math.min(worst, (ink + .05) / (bg + .05));
            opaqueGlyphPixels++;
          }
        }
        expect(opaqueGlyphPixels, greaterThan(10), reason: entry.key);
        expect(worst, greaterThanOrEqualTo(7), reason: '$surface ${entry.key}');
        debugPrint(
          'ART-CHECK $surface ${entry.key}: ${worst.toStringAsFixed(2)}:1 minimum, $opaqueGlyphPixels pixels',
        );
      }
    });
  }
}

TextSpan _transparent(TextSpan span) => TextSpan(
  text: span.text,
  style: (span.style ?? const TextStyle()).copyWith(color: Colors.transparent),
  children: span.children
      ?.map((child) => child is TextSpan ? _transparent(child) : child)
      .toList(),
);

double _luminance(ByteData data, int offset) => Color.fromARGB(
  255,
  data.getUint8(offset),
  data.getUint8(offset + 1),
  data.getUint8(offset + 2),
).computeLuminance();
