import 'package:dynamic_toolbar_actions/meta_toolbar_actions.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/material_compat.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart';

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _secondary(WidgetTester tester, Finder target) async {
  await tester.tap(
    target,
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await tester.pumpAndSettle();
}

SyncTaskState _state(
  String task, {
  DateTime? deadline,
  DateTime? due,
  String status = 'success',
}) => (
  task: task,
  status: status,
  startedBy: 84,
  startedAt: DateTime(2026, 5, 6, 9, 30).toUtc(),
  finishedAt: DateTime(2026, 5, 6, 9, 32).toUtc(),
  lastSuccessAt: DateTime(2026, 5, 5, 8).toUtc(),
  nextScheduledAt: due,
  nextAllowedAt: deadline,
);

Future<void> _mount(
  WidgetTester tester, {
  required List<SyncTaskState> rows,
  double width = 400,
  SyncSchedule? schedule,
  SyncSchedule? units,
  Future<bool> Function()? backup,
  String? Function(Object)? detail,
}) async {
  final controller = SyncToolbarController(
    clock: tester.binding.clock.now,
    syncState: () async => rows,
    pollInterval: const Duration(minutes: 1),
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => MetaToolbarActions(
            availableWidthOverride: width,
            items: [
              controller.buildBackupAction(
                context: context,
                runBackup: backup ?? () async => fail('Unexpected backup'),
                errorDetail: detail,
              ),
              ...controller.buildHrActions(
                context: context,
                userSchedule: schedule,
                unitSchedule: units,
                syncUnits: units == null
                    ? null
                    : () async => fail('Unexpected unit import'),
                syncUsers: () async => fail('Unexpected sync'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => NotificationService.discardQueue(dismissCurrent: true));

  testWidgets('a Svodka action shows both runs and cancels without saving', (
    tester,
  ) async {
    final controller = SyncToolbarController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => MetaToolbarActions(
              availableWidthOverride: 400,
              items: [
                controller.buildAction(
                  context: context,
                  task: 'svodkaUnits',
                  icon: Icons.business,
                  baseTooltip: 'Svodka units',
                  runTask: () async => fail('Unexpected sync'),
                  schedule: SyncSchedule.unitsBeforeUsers(
                    label: 'Automatic Svodka unit sync',
                    loadHours: () async => 24,
                    saveHours: (_) async => fail('Unexpected save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final target = _key('admin-sync-toolbar-svodkaUnits');
    await _secondary(tester, target);
    await tester.tap(_key('sync-info-svodkaUnits'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('5 minutes before user sync and every 24 h'),
      findsOneWidget,
    );
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await _secondary(tester, target);
    await tester.tap(_key('sync-schedule-svodkaUnits'));
    await tester.pumpAndSettle();
    expect(find.text('Automatic Svodka unit sync'), findsOneWidget);
    final linked = _key('sync-interval-linked');
    expect(tester.widget<CheckboxListTile>(linked).value, isFalse);
    await tester.tap(linked);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(linked, findsNothing);
  });

  testWidgets(
    'linked units are the default and extra runs can be added or removed in overflow',
    (tester) async {
      var hours = 0;
      await _mount(
        tester,
        rows: [],
        width: 48,
        units: SyncSchedule.hrUnits(
          getUnitSyncIntervalHours: () async => hours,
          setUnitSyncIntervalHours: (value) async => hours = value,
        ),
      );
      Future<void> open(String action) async {
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        await tester.longPress(_key('admin-sync-menu-hrUnits'));
        await tester.pumpAndSettle();
        await tester.tap(_key('sync-$action-hrUnits'));
        await tester.pumpAndSettle();
      }

      final linked = _key('sync-interval-linked');
      final input = _key('sync-interval-hours');
      final save = _key('sync-interval-save');
      await open('schedule');
      expect(tester.widget<CheckboxListTile>(linked).value, isTrue);
      expect(input, findsNothing);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.tap(linked);
      await tester.pumpAndSettle();
      expect(find.text('168'), findsOneWidget);
      await tester.enterText(input, '0');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(input, '12');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(hours, 12);
      await open('schedule');
      expect(tester.widget<CheckboxListTile>(linked).value, isFalse);
      expect(find.text('12'), findsOneWidget);
      await tester.tap(linked);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(hours, 0);
      await open('info');
      expect(find.textContaining('5 minutes before user sync'), findsOneWidget);
    },
  );

  testWidgets(
    'keyboard menu shows a manual-only schedule without firing the action',
    (tester) async {
      await _mount(tester, rows: []);
      final target = _key('admin-sync-toolbar-backup');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        Focus.of(
          tester.element(
            find.descendant(
              of: target,
              matching: find.byIcon(Icons.backup_outlined),
            ),
          ),
        ).hasFocus,
        isTrue,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      await tester.tap(_key('sync-schedule-backup'));
      await tester.pumpAndSettle();
      expect(find.text('Manual runs only'), findsOneWidget);
      expect(_key('sync-interval-save'), findsNothing);
    },
  );

  testWidgets(
    'right-click opens the menu without starting a backup, Run now starts once',
    (tester) async {
      var runs = 0;
      await _mount(
        tester,
        rows: [],
        backup: () async {
          runs++;
          return true;
        },
      );
      final target = _key('admin-sync-toolbar-backup');
      await _secondary(tester, target);
      expect(runs, 0);
      expect(find.text('Run now'), findsOneWidget);
      expect(find.text('Schedule'), findsOneWidget);
      expect(find.text('Info'), findsOneWidget);
      await tester.tap(_key('sync-run-backup'));
      await tester.pumpAndSettle();
      expect(runs, 1);
      expect(find.text('Run now'), findsNothing);
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(runs, 2);
    },
  );

  testWidgets(
    'disabled primary action keeps selectable history and safe failure details',
    (tester) async {
      final rows = <SyncTaskState>[];
      await _mount(
        tester,
        rows: rows,
        backup: () async {
          rows.add(
            _state(
              'backup',
              status: 'error',
              due: DateTime(2026, 5, 7, 18).toUtc(),
              deadline: tester.binding.clock.now().add(
                const Duration(minutes: 3),
              ),
            ),
          );
          throw StateError('unsafe payload');
        },
        detail: (_) => 'Backup service unavailable',
      );
      final target = _key('admin-sync-toolbar-backup');
      await tester.tap(target);
      await tester.pumpAndSettle();
      final button = tester.widget<IconButton>(target);
      expect(button.onPressed, isNull);
      expect(button.tooltip, contains('Backup service unavailable'));
      expect(button.tooltip, isNot(contains('unsafe payload')));
      await tester.longPress(target);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MenuItemButton>(_key('sync-run-backup')).onPressed,
        isNull,
      );
      await tester.tap(_key('sync-info-backup'));
      await tester.pumpAndSettle();
      final info = _key('sync-details-backup');
      expect(
        find.descendant(of: info, matching: find.byType(SelectionArea)),
        findsOneWidget,
      );
      for (final text in [
        'Backup service unavailable',
        'Admin #84',
        'Finished: 2026-05-06 09:32:00',
        'Last success: 2026-05-05 08:00:00',
        'Next automatic run: 2026-05-07 18:00:00',
        'Available in',
        'Available at',
      ]) {
        expect(
          find.descendant(of: info, matching: find.textContaining(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.textContaining('unsafe payload'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await _secondary(tester, target);
      await tester.tap(_key('sync-schedule-backup'));
      await tester.pumpAndSettle();
      expect(find.text('Managed by the server'), findsOneWidget);
      expect(_key('sync-interval-save'), findsNothing);
    },
  );

  testWidgets(
    'overflow editor loads on demand, retries and validates without running sync',
    (tester) async {
      var loads = 0;
      final saves = <int>[];
      await _mount(
        tester,
        width: 48,
        rows: [
          _state(
            'hrUsers',
            deadline: tester.binding.clock.now().add(
              const Duration(minutes: 2),
            ),
          ),
        ],
        schedule: SyncSchedule.hrUsers(
          getUserSyncIntervalHours: () async {
            if (loads++ == 0) throw StateError('private');
            return 12;
          },
          setUserSyncIntervalHours: (hours) async {
            saves.add(hours);
            return hours;
          },
        ),
      );
      expect(_key('sync-interval-edit'), findsNothing);
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.longPress(_key('admin-sync-menu-hrUsers'));
      await tester.pumpAndSettle();
      expect(loads, 0);
      expect(
        tester.widget<MenuItemButton>(_key('sync-run-hrUsers')).onPressed,
        isNull,
      );
      await tester.tap(_key('sync-schedule-hrUsers'));
      await tester.pumpAndSettle();
      expect(find.textContaining('private'), findsNothing);
      await tester.tap(find.text('Load failed. Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Every 12 h'), findsOneWidget);
      final input = _key('sync-interval-hours');
      final save = _key('sync-interval-save');
      for (final invalid in ['0', '3', '169', '12']) {
        await tester.enterText(input, invalid);
        await tester.pump();
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
      }
      await tester.enterText(input, '168');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saves, [168]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(_key('admin-sync-menu-hrUsers'), findsNothing);
    },
  );

  testWidgets(
    'right-click on an overflow entry follows cooldown expiry in place',
    (tester) async {
      var runs = 0;
      await _mount(
        tester,
        width: 48,
        rows: [
          _state(
            'backup',
            deadline: tester.binding.clock.now().add(
              const Duration(seconds: 5),
            ),
          ),
        ],
        backup: () async {
          runs++;
          return true;
        },
      );
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await _secondary(tester, _key('admin-sync-menu-backup'));
      final run = _key('sync-run-backup');
      expect(tester.widget<MenuItemButton>(run).onPressed, isNull);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(tester.widget<MenuItemButton>(run).onPressed, isNotNull);
      await tester.tap(run);
      await tester.pumpAndSettle();
      expect(runs, 1);
      expect(find.text('Run now'), findsNothing);
      expect(_key('admin-sync-menu-backup'), findsNothing);
    },
  );
}
