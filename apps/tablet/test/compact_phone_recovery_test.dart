import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tripling_table/domain/table_state.dart';
import 'package:tripling_table/main.dart';
import 'package:tripling_table/state/table_controller.dart';
import 'package:tripling_table/storage/table_repository.dart';
import 'package:tripling_table/ui/table_screen.dart';

class _FailingOpen extends TableRepository {
  @override
  Future<TableLoadResult> open() async => throw const FormatException(
    '/private/example/path PAYLOAD_MUST_NOT_LEAK',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Box<String> mainBox;
  late Box<String> previous;
  late TableController controller;
  const corrupt = 'SYNTHETIC_SECRET_PATH /malformed/table.json';

  setUp(() async {
    root = await Directory.systemTemp.createTemp('compact-recovery-');
    Hive.init(root.path);
    mainBox = await Hive.openBox<String>(TableRepository.boxName);
    previous = await Hive.openBox<String>(
      '${TableRepository.boxName}_previous',
    );
    await mainBox.put('current', corrupt);
    controller = TableController(
      repository: TableRepository.forTesting(openBox: Hive.openBox<String>),
    );
  });

  tearDown(() async {
    controller.dispose();
    await Hive.close();
    await root.delete(recursive: true);
  });

  Future<void> phone(
    WidgetTester tester,
    Widget app, {
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app);
  }

  testWidgets(
    'unreadable save puts Retry before sanitized details; retry does not replace raw bytes',
    (tester) async {
      await tester.runAsync(controller.initialize);
      expect(controller.ready, isFalse);
      expect(controller.startupIssue!.originalKept, isTrue);
      final app = TriplingTableApp(controller: controller);
      await tester.runAsync(() async {
        await phone(tester, app, size: const Size(320, 568));
        await controller.initialize();
      });
      await tester.pumpAndSettle();
      final retry = find.text('Try again');
      final details = find.text('Technical details');
      expect(find.text('Couldn’t open this table'), findsOneWidget);
      expect(find.text('Your original save was kept.'), findsOneWidget);
      expect(retry.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(retry).dy,
        lessThan(tester.getTopLeft(details).dy),
      );
      expect(find.textContaining('SYNTHETIC_SECRET_PATH'), findsNothing);
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(find.textContaining('Unreadable table save'), findsOneWidget);
      expect(find.textContaining('/malformed/table.json'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(retry);
        await controller.initialize();
      });
      await tester.pumpAndSettle();
      expect(mainBox.get('current'), corrupt);
      expect(
        mainBox.toMap().entries.where(
          (e) =>
              e.key.toString().startsWith('quarantine_') && e.value == corrupt,
        ),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'startup does not promise preservation after an unclassified failure',
    (tester) async {
      final failure = TableController(repository: _FailingOpen());
      addTearDown(failure.dispose);
      await phone(tester, TriplingTableApp(controller: failure));
      await tester.pumpAndSettle();
      expect(find.text('Your original save was kept.'), findsNothing);
      expect(find.textContaining('PAYLOAD_MUST_NOT_LEAK'), findsNothing);
      await tester.tap(find.text('Technical details'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Unable to read table storage'),
        findsOneWidget,
      );
      expect(find.textContaining('/private/example/path'), findsNothing);
    },
  );

  testWidgets(
    'recovered phone stays playable, with compact, sanitized details',
    (tester) async {
      final saved = TabletState.initial();
      await tester.runAsync(() async {
        await previous.put(
          'current',
          TableRepository.encodeGeneration(saved, sequence: 1),
        );
        await controller.initialize();
      });
      expect(controller.ready, isTrue);
      expect(mainBox.get('current'), corrupt);
      await phone(
        tester,
        MaterialApp(
          home: TableScreen(
            controller: controller,
            enablePhonePresentation: true,
            compactPlayerOne: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Opened an earlier save. Original kept.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('phone-action-add-token')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Recovered earlier table save'),
        findsOneWidget,
      );
      expect(find.textContaining('SYNTHETIC_SECRET_PATH'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('phone-action-add-token')).hitTestable(),
        findsOneWidget,
      );
      expect(mainBox.get('current'), corrupt);
    },
  );
}
