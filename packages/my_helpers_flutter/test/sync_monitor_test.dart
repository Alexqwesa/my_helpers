import 'dart:async';

import 'package:dynamic_toolbar_actions/meta_toolbar_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart';

SyncTaskState _job(String task, String status, {int? admin = 42}) => (
  task: task,
  status: status,
  startedAt: DateTime.utc(2026, 4, 2),
  startedBy: admin,
  finishedAt: status == 'running' ? null : DateTime.utc(2026, 4, 2, 0, 1),
);

Future<void> _mount(
  WidgetTester tester,
  SyncToolbarController controller, {
  Future<bool> Function()? backup,
  double width = 450,
  SyncToolbarButton button = backupSyncButton,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => Column(
            children: [
              MetaToolbarActions(
                availableWidthOverride: width,
                items: [
                  controller.buildBackupAction(
                    context: context,
                    runBackup: backup ?? () async => true,
                    button: button,
                  ),
                  ...controller.buildHrActions(
                    context: context,
                    syncUsers: () async => null,
                  ),
                ],
              ),
              controller.buildActivity(context),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  final backup = find.byKey(const ValueKey('admin-sync-toolbar-backup'));
  final users = find.byKey(const ValueKey('admin-sync-toolbar-hrUsers'));
  tearDown(() => NotificationService.discardQueue(dismissCurrent: true));

  testWidgets(
    'a new screen restores running and completed jobs without triggering actions',
    (tester) async {
      var rows = [_job('hrUsers', 'running')];
      var calls = 0;
      SyncToolbarController create() =>
          SyncToolbarController(syncState: () async => rows);
      final first = create();
      await _mount(
        tester,
        first,
        backup: () async {
          calls++;
          return true;
        },
      );
      expect(find.textContaining('Admin #42'), findsOneWidget);
      expect(tester.widget<IconButton>(backup).onPressed, isNull);
      expect(tester.widget<IconButton>(users).tooltip, contains('Admin #42'));
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();

      final afterReload = create();
      addTearDown(afterReload.dispose);
      await _mount(tester, afterReload);
      expect(
        find.byKey(const ValueKey('admin-sync-toolbar-progress-hrUsers')),
        findsOneWidget,
      );
      rows = [_job('hrUsers', 'success'), _job('backup', 'error')];
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        tester.widget<IconButton>(users).tooltip,
        contains('Last result: success'),
      );
      expect(
        tester.widget<IconButton>(backup).tooltip,
        contains('Last result: error'),
      );
      expect(calls, 0);
      final next = create();
      addTearDown(next.dispose);
      await _mount(tester, next);
      expect(
        tester.widget<IconButton>(backup).tooltip,
        contains('Last result: error'),
      );
      expect(tester.widget<IconButton>(backup).onPressed, isNotNull);
    },
  );

  testWidgets('an accepted backup stays busy until the server finishes', (
    tester,
  ) async {
    final rows = <SyncTaskState>[];
    final controller = SyncToolbarController(syncState: () async => rows);
    addTearDown(controller.dispose);
    await _mount(
      tester,
      controller,
      backup: () async {
        rows.add(_job('backup', 'running'));
        return true;
      },
    );
    await tester.tap(backup);
    await tester.pump();
    await tester.pump();
    expect(tester.widget<IconButton>(users).onPressed, isNull);
    expect(tester.widget<IconButton>(backup).tooltip, contains('Working'));
    rows[0] = _job('backup', 'success');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(
      tester.widget<IconButton>(backup).tooltip,
      contains('Last result: success'),
    );
    expect(tester.widget<IconButton>(users).onPressed, isNotNull);
  });

  testWidgets('scheduled overflow work remains visible and cannot be tapped', (
    tester,
  ) async {
    final controller = SyncToolbarController(
      syncState: () async => [_job('backup', 'running', admin: null)],
    );
    addTearDown(controller.dispose);
    await _mount(tester, controller, width: 48);
    expect(find.textContaining('Scheduled'), findsOneWidget);
    expect(find.textContaining('Backup now'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('admin-sync-menu-progress-backup')),
      findsOneWidget,
    );
    expect(find.text('Sync HR users'), findsOneWidget);
  });

  testWidgets('failed status reads retry safely and stop polling at disposal', (
    tester,
  ) async {
    var polls = 0;
    final controller = SyncToolbarController(
      syncState: () async {
        if (++polls == 1) throw StateError('private data');
        return [];
      },
    );
    await _mount(tester, controller);
    expect(find.textContaining('Retrying'), findsOneWidget);
    expect(find.textContaining('private data'), findsNothing);
    expect(tester.widget<IconButton>(backup).onPressed, isNull);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(backup).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump(const Duration(minutes: 1));
    expect(polls, 2);
  });

  testWidgets('an old snapshot cannot clear a newer running state', (
    tester,
  ) async {
    final old = Completer<List<SyncTaskState>>();
    var calls = 0;
    final controller = SyncToolbarController(
      syncState: () async =>
          ++calls == 1 ? old.future : [_job('backup', 'running')],
    );
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    expect(tester.widget<IconButton>(users).onPressed, isNull);
    await controller.refreshState();
    old.complete([]);
    await tester.pump();
    expect(tester.widget<IconButton>(users).onPressed, isNull);
    expect(find.textContaining('Admin #42'), findsOneWidget);
  });

  testWidgets(
    'the optional backup preset supports overrides and a declined request is an error',
    (tester) async {
      final controller = SyncToolbarController();
      addTearDown(controller.dispose);
      await _mount(
        tester,
        controller,
        button: backupSyncButton.copyWith(
          icon: Icons.save,
          tooltip: 'Take snapshot',
        ),
        backup: () async => false,
      );
      expect(find.byTooltip('Take snapshot'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.save));
      await tester.pumpAndSettle();
      expect(
        tester.widget<IconButton>(backup).tooltip,
        contains('Last result: error'),
      );
    },
  );
}
