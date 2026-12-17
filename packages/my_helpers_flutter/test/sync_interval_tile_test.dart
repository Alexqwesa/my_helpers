import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/material_compat.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart';

void main() {
  final edit = find.byKey(const ValueKey('sync-interval-edit'));
  final input = find.byKey(const ValueKey('sync-interval-hours'));
  final save = find.byKey(const ValueKey('sync-interval-save'));
  Future<void> pump(WidgetTester tester, Widget tile) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: tile)));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(edit);
    await tester.pumpAndSettle();
  }

  testWidgets('displays saved value and validates both bounds before writing', (
    tester,
  ) async {
    final saved = <int>[];
    await pump(
      tester,
      SyncIntervalTile.hrUsers(
        getUserSyncIntervalHours: () async => 12,
        setUserSyncIntervalHours: (hours) async {
          saved.add(hours);
          return hours;
        },
      ),
    );
    expect(find.text('Every 12 h'), findsOneWidget);
    await open(tester);
    expect(find.textContaining('once every 5 minutes'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    for (final invalid in ['', '3', '169', '4.5', '0x80', 'abc']) {
      await tester.enterText(input, invalid);
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    }
    expect(saved, isEmpty);
    await tester.enterText(input, '4');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Every 4 h'), findsOneWidget);
    await open(tester);
    await tester.enterText(input, '168');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Weekly (168 h)'), findsOneWidget);
    expect(saved, [4, 168]);
  });

  testWidgets(
    'failed load offers retry and cancelling leaves the interval alone',
    (tester) async {
      var loads = 0;
      await pump(
        tester,
        SyncIntervalTile(
          label: 'Refresh catalog',
          minHours: 1,
          maxHours: 8,
          loadHours: () async {
            if (loads++ == 0) throw StateError('secret');
            return 2;
          },
          saveHours: (_) => fail('Unexpected write'),
        ),
      );
      expect(find.text('Load failed. Retry'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(find.text('Every 2 h'), findsOneWidget);
      await open(tester);
      await tester.enterText(input, '8');
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Every 2 h'), findsOneWidget);
    },
  );

  testWidgets(
    'failed save keeps the current value and blocks duplicate submits while retrying',
    (tester) async {
      final pending = Completer<int>();
      var attempts = 0;
      await pump(
        tester,
        SyncIntervalTile.hrUsers(
          getUserSyncIntervalHours: () async => 168,
          setUserSyncIntervalHours: (hours) async {
            if (++attempts == 1) throw StateError('secret');
            return pending.future;
          },
        ),
      );
      await open(tester);
      await tester.enterText(input, '8');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Save failed. Retry'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      expect(find.text('Weekly (168 h)'), findsOneWidget);
      final retry = tester.widget<FilledButton>(save).onPressed!;
      retry();
      retry();
      await tester.pump();
      expect(attempts, 2);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      pending.complete(8);
      await tester.pumpAndSettle();
      expect(find.text('Every 8 h'), findsOneWidget);
    },
  );

  testWidgets('compact layouts wrap the title and show the saved hours', (
    tester,
  ) async {
    await pump(
      tester,
      SizedBox(
        width: 260,
        child: SyncIntervalTile.hrUsers(
          getUserSyncIntervalHours: () async => 168,
          setUserSyncIntervalHours: (hours) async => hours,
        ),
      ),
    );
    expect(find.text('Weekly (168 h)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
