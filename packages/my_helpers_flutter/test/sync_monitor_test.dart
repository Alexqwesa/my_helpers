import 'dart:async';

import 'package:dynamic_toolbar_actions/meta_toolbar_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/material_compat.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart';

SyncTaskState _job(
  String task,
  String status, {
  int? admin = 42,
  DateTime? nextAllowedAt,
  DateTime? lastSuccessAt,
  DateTime? nextScheduledAt,
}) => (
  nextAllowedAt: nextAllowedAt,
  lastSuccessAt: lastSuccessAt,
  nextScheduledAt: nextScheduledAt,
  task: task,
  status: status,
  startedAt: status == 'idle' ? null : DateTime.utc(2026, 4, 2),
  startedBy: admin,
  finishedAt: status == 'running' || status == 'idle'
      ? null
      : DateTime.utc(2026, 4, 2, 0, 1),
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

  testWidgets(
    'only the limited action counts down, then enables between polls',
    (tester) async {
      final clock = tester.binding.clock.now;
      final end = clock().toUtc().add(
        const Duration(seconds: 3, milliseconds: 500),
      );
      var polls = 0;
      final controller = SyncToolbarController(
        clock: clock,
        pollInterval: const Duration(minutes: 1),
        syncState: () async {
          polls++;
          return [_job('hrUsers', 'error', nextAllowedAt: end)];
        },
      );
      addTearDown(controller.dispose);
      await _mount(tester, controller);
      IconButton sync() => tester.widget<IconButton>(users);
      expect(sync().onPressed, isNull);
      expect(sync().tooltip, contains('Last result: error'));
      expect(sync().tooltip, contains('Available in 00:04'));
      final tooltip = find.descendant(
        of: users,
        matching: find.byType(Tooltip),
      );
      tester.state<TooltipState>(tooltip).ensureTooltipVisible();
      await tester.pump();
      expect(
        find.textContaining('Available in 00:04', findRichText: true),
        findsOneWidget,
      );
      expect(tester.widget<IconButton>(backup).onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 1));
      expect(sync().tooltip, contains('Available in 00:03'));
      expect(
        find.textContaining('Available in 00:03', findRichText: true),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 2499));
      expect(sync().onPressed, isNull);
      expect(sync().tooltip, contains('Available in 00:01'));
      await tester.pump(const Duration(milliseconds: 1));
      expect(sync().onPressed, isNotNull);
      expect(sync().tooltip, isNot(contains('Available in')));
      expect(sync().tooltip, contains('Last result: error'));
      expect(polls, 1);
    },
  );

  testWidgets(
    'tooltips distinguish local completion, automatic schedule and cooldown',
    (tester) async {
      final clock = tester.binding.clock.now;
      final last = DateTime(2026, 4, 2, 9, 15, 32).toUtc();
      final next = DateTime(2026, 4, 8, 18, 30).toUtc();
      final rows = [
        _job(
          'backup',
          'error',
          lastSuccessAt: last,
          nextScheduledAt: next,
          nextAllowedAt: clock().toUtc().add(const Duration(minutes: 2)),
        ),
        _job('hrUsers', 'idle', admin: null, nextScheduledAt: next),
      ];
      final controller = SyncToolbarController(
        syncState: () async => rows,
        clock: clock,
      );
      addTearDown(controller.dispose);
      await _mount(tester, controller);
      final failed = tester.widget<IconButton>(backup);
      expect(failed.tooltip, contains('Last result: error'));
      expect(failed.tooltip, contains('Last success: 2026-04-02 09:15:32'));
      expect(
        failed.tooltip,
        contains('Next automatic run: 2026-04-08 18:30:00'),
      );
      expect(failed.tooltip, contains('Available in 02:00'));
      expect(failed.onPressed, isNull);
      final idle = tester.widget<IconButton>(users);
      expect(idle.onPressed, isNotNull);
      expect(idle.tooltip, contains('Last success: No record'));
      expect(idle.tooltip, contains('Next automatic run: 2026-04-08 18:30:00'));
      expect(idle.tooltip, isNot(contains('Last result:')));
      rows[1] = _job(
        'hrUsers',
        'running',
        lastSuccessAt: last,
        nextScheduledAt: next,
      );
      await controller.refreshState();
      await tester.pump();
      expect(
        tester.widget<IconButton>(users).tooltip,
        contains('Last success: 2026-04-02 09:15:32'),
      );
      expect(tester.widget<IconButton>(users).tooltip, contains('Working'));
      expect(
        tester.widget<IconButton>(backup).tooltip,
        contains('Next automatic run: 2026-04-08 18:30:00'),
      );
    },
  );

  testWidgets(
    'overflow displays both times and refreshes an open menu when the schedule changes',
    (tester) async {
      final rows = [
        _job(
          'hrUsers',
          'success',
          lastSuccessAt: DateTime(2026, 4, 1, 8, 23).toUtc(),
          nextScheduledAt: DateTime(2026, 4, 2, 12, 45).toUtc(),
        ),
      ];
      final controller = SyncToolbarController(syncState: () async => rows);
      addTearDown(controller.dispose);
      await _mount(tester, controller, width: 48);
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      Finder line(String task, String text) => find.descendant(
        of: find.byKey(ValueKey('admin-sync-menu-$task')),
        matching: find.text(text),
      );
      expect(
        line('hrUsers', 'Last success: 2026-04-01 08:23:00'),
        findsOneWidget,
      );
      expect(
        line('hrUsers', 'Next automatic run: 2026-04-02 12:45:00'),
        findsOneWidget,
      );
      expect(line('backup', 'Last success: No record'), findsOneWidget);
      expect(
        line('backup', 'Next automatic run: Not scheduled'),
        findsOneWidget,
      );
      rows.add(
        _job(
          'backup',
          'success',
          lastSuccessAt: DateTime(2026, 4, 2, 22).toUtc(),
          nextScheduledAt: DateTime(2026, 4, 3, 22).toUtc(),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(
        line('backup', 'Last success: 2026-04-02 22:00:00'),
        findsOneWidget,
      );
      expect(
        line('backup', 'Next automatic run: 2026-04-03 22:00:00'),
        findsOneWidget,
      );
      expect(find.textContaining('Not scheduled'), findsNothing);
      final hint = tester.widget<Tooltip>(
        find.byKey(const ValueKey('admin-sync-menu-tooltip-backup')),
      );
      expect(hint.message, contains('Next automatic run: 2026-04-03 22:00:00'));
    },
  );

  testWidgets('a new backup limit blocks stale taps and survives a reload', (
    tester,
  ) async {
    final clock = tester.binding.clock.now;
    final rows = <SyncTaskState>[];
    SyncToolbarController create() =>
        SyncToolbarController(clock: clock, syncState: () async => rows);
    final first = create();
    var calls = 0;
    await _mount(
      tester,
      first,
      backup: () async {
        calls++;
        return true;
      },
    );
    final oldTap = tester.widget<IconButton>(backup).onPressed!;
    rows.add(
      _job(
        'backup',
        'success',
        nextAllowedAt: clock().toUtc().add(
          const Duration(hours: 23, minutes: 59, seconds: 10),
        ),
      ),
    );
    await first.refreshState();
    oldTap();
    await tester.pump();
    expect(calls, 0);
    expect(tester.widget<IconButton>(backup).onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();

    await tester.pump(const Duration(minutes: 1));
    final second = create();
    addTearDown(second.dispose);
    await _mount(tester, second);
    expect(
      tester.widget<IconButton>(backup).tooltip,
      contains('Available in 23:58:10'),
    );
    expect(tester.widget<IconButton>(backup).onPressed, isNull);
    expect(tester.widget<IconButton>(users).onPressed, isNotNull);
    rows.clear();
    await second.refreshState();
    await tester.pump();
    expect(tester.widget<IconButton>(backup).onPressed, isNotNull);
  });

  testWidgets(
    'open overflow menu follows new deadlines and becomes tappable at expiry',
    (tester) async {
      final clock = tester.binding.clock.now;
      final rows = <SyncTaskState>[];
      final controller = SyncToolbarController(
        clock: clock,
        pollInterval: const Duration(minutes: 1),
        syncState: () async => rows,
      );
      addTearDown(controller.dispose);
      var calls = 0;
      await _mount(
        tester,
        controller,
        width: 48,
        backup: () async {
          calls++;
          return true;
        },
      );
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      final item = find.byKey(const ValueKey('admin-sync-menu-backup'));
      expect(item, findsOneWidget);
      rows.add(
        _job(
          'backup',
          'success',
          nextAllowedAt: clock().toUtc().add(const Duration(seconds: 3)),
        ),
      );
      await controller.refreshState();
      await tester.pump();
      expect(find.text('Available in 00:03'), findsOneWidget);
      final tooltip = find.byKey(
        const ValueKey('admin-sync-menu-tooltip-backup'),
      );
      expect(
        tester.widget<Tooltip>(tooltip).message,
        contains('Available in 00:03'),
      );
      await tester.tap(item);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 0);
      expect(find.text('Available in 00:02'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Available in'), findsNothing);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(item, findsNothing);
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
