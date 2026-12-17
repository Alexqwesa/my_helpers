import 'dart:async';

import 'package:dynamic_toolbar_actions/meta_toolbar_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/material_compat.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart';

void main() {
  tearDown(() => NotificationService.discardQueue(dismissCurrent: true));

  group('SyncToolbarController', () {
    testWidgets('one connected standard method needs no placeholder callback', (
      tester,
    ) async {
      final roles = <String>[];
      var refreshes = 0;
      Future<void> importUsers({
        required String defaultRole,
        List<String>? scopes,
      }) async {
        roles.add(defaultRole);
      }

      await _pumpToolbar(
        tester,
        width: 400,
        itemBuilder: (context, controller) {
          return controller.buildHrActions(
            context: context,
            adminHrImporter: HrSyncApi(importUsersFromMssql: importUsers),
            onUsersSynced: () => refreshes++,
          );
        },
      );
      expect(find.byIcon(Icons.apartment), findsNothing);
      expect(roles, isEmpty);
      await tester.tap(find.byIcon(Icons.group));
      await tester.pumpAndSettle();
      expect(roles, ['user']);
      expect(refreshes, 1);
    });

    testWidgets(
      'customized presets keep their operation and caller-defined order',
      (tester) async {
        final calls = <String>[];
        await _pumpToolbar(
          tester,
          width: 400,
          itemBuilder: (context, controller) {
            return controller.buildHrActions(
              context: context,
              buttons: [
                HrSyncButtons.units.copyWith(
                  icon: Icons.business,
                  tooltip: 'Branches',
                  toolbarWidth: 56,
                ),
                HrSyncButtons.users,
              ],
              adminHrImporter: HrSyncApi(
                defaultRole: 'Customer',
                importUsersFromMssql: ({String? defaultRole}) async {
                  calls.add('users $defaultRole');
                  return 'Done';
                },
                importUnitsFromMssql: () async => calls.add('standard'),
              ),
              syncUnits: () async {
                calls.add('custom');
                return null;
              },
              onUnitsSynced: () => calls.add('refreshed'),
            );
          },
        );
        final branches = find.byTooltip('Branches');
        expect(
          tester.getCenter(branches).dx,
          lessThan(tester.getCenter(find.byIcon(Icons.group)).dx),
        );
        await tester.tap(find.byIcon(Icons.business));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.group));
        await tester.pumpAndSettle();
        expect(calls, ['custom', 'refreshed', 'users Customer']);
      },
    );

    testWidgets(
      'selection hides unchosen operations in overflow and honors menu overrides',
      (tester) async {
        var runs = 0;
        await _pumpToolbar(
          tester,
          width: 48,
          itemBuilder: (context, controller) {
            return controller.buildHrActions(
              context: context,
              buttons: [
                HrSyncButtons.units.copyWith(
                  menuLabel: 'Sync branches',
                  hidePriority: 10,
                ),
              ],
              adminHrImporter: HrSyncApi(
                importUsersFromMssql: ({required defaultRole}) async =>
                    fail('hidden action'),
                importUnitsFromMssql: () async => runs++,
              ),
            );
          },
        );
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        expect(find.text('Sync HR users'), findsNothing);
        await tester.tap(find.text('Sync branches'));
        await tester.pumpAndSettle();
        expect(runs, 1);
      },
    );

    testWidgets('empty selection and custom buttons work without any HR API', (
      tester,
    ) async {
      var calls = 0;
      await _pumpToolbar(
        tester,
        width: 400,
        itemBuilder: (context, controller) {
          return [
            ...controller.buildHrActions(
              context: context,
              buttons: const [],
              syncUsers: () async => null,
            ),
            controller.buildButton(
              context: context,
              button: const SyncToolbarButton(
                task: 'catalog',
                icon: Icons.book,
                tooltip: 'Sync catalog',
              ),
              runTask: () async {
                calls++;
                return null;
              },
            ),
          ];
        },
      );
      expect(find.byIcon(Icons.group), findsNothing);
      await tester.tap(find.byTooltip('Sync catalog'));
      await tester.pumpAndSettle();
      expect(calls, 1);
    });

    testWidgets('late responses after a timeout cannot refresh the app', (
      tester,
    ) async {
      final pending = Completer<void>();
      var refreshes = 0;
      await _pumpToolbar(
        tester,
        width: 400,
        itemBuilder: (context, controller) => controller.buildHrActions(
          context: context,
          adminHrImporter: HrSyncApi(
            timeout: const Duration(seconds: 1),
            importUnitsFromMssql: () => pending.future,
          ),
          onUnitsSynced: () => refreshes++,
        ),
      );
      await tester.tap(find.byIcon(Icons.apartment));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final button = tester.widget<IconButton>(
        find.byKey(const ValueKey('admin-sync-toolbar-hrUnits')),
      );
      expect(button.onPressed, isNotNull);
      expect(button.tooltip, contains('Last result: error'));
      pending.complete();
      await tester.pumpAndSettle();
      expect(refreshes, 0);
    });

    testWidgets('leaving the screen during an import skips refresh', (
      tester,
    ) async {
      final pending = Completer<String?>();
      var refreshes = 0;
      await _pumpToolbar(
        tester,
        width: 400,
        itemBuilder: (context, controller) => controller.buildHrActions(
          context: context,
          syncUsers: () => pending.future,
          onUsersSynced: () => refreshes++,
        ),
      );
      await tester.tap(find.byIcon(Icons.group));
      await tester.pumpWidget(const SizedBox.shrink());
      pending.complete('Done');
      await tester.pumpAndSettle();
      expect(refreshes, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed API does not refresh and may be retried', (
      tester,
    ) async {
      var refreshes = 0;
      var runs = 0;
      await _pumpToolbar(
        tester,
        width: 400,
        itemBuilder: (context, controller) {
          return controller.buildHrActions(
            context: context,
            adminHrImporter: HrSyncApi(
              importUnitsFromMssql: () async {
                if (++runs == 1) throw StateError('private detail');
                return null;
              },
            ),
            onUnitsSynced: () => refreshes++,
          );
        },
      );
      await tester.tap(find.byIcon(Icons.apartment));
      await tester.pumpAndSettle();
      expect(refreshes, 0);
      await tester.tap(find.byIcon(Icons.apartment));
      await tester.pumpAndSettle();
      expect(refreshes, 1);
    });

    testWidgets(
      'toolbar button updates tooltip and color after a successful run',
      (tester) async {
        await _pumpToolbar(
          tester,
          width: 700,
          itemBuilder: (context, controller) {
            return [
              controller.buildAction(
                context: context,
                task: 'hrUsers',
                icon: Icons.group,
                baseTooltip: 'Update users from HR DB',
                menuLabel: 'Sync HR users',
                hidePriority: 1,
                runTask: () async {},
              ),
            ];
          },
        );

        await tester.tap(
          find.byKey(const ValueKey('admin-sync-toolbar-hrUsers')),
        );
        await tester.pumpAndSettle();

        final toolbarButton = tester.widget<IconButton>(
          find.byKey(const ValueKey('admin-sync-toolbar-hrUsers')),
        );
        expect(toolbarButton.tooltip, contains('Update users from HR DB'));
        expect(toolbarButton.tooltip, contains('Last result: success'));

        final icon = tester.widget<Icon>(
          find.byKey(const ValueKey('admin-sync-toolbar-icon-hrUsers')),
        );
        expect(
          icon.color,
          equals(ThemeData(useMaterial3: false).colorScheme.primary),
        );
      },
    );

    testWidgets('toolbar button updates tooltip and color after an error', (
      tester,
    ) async {
      await _pumpToolbar(
        tester,
        width: 700,
        itemBuilder: (context, controller) {
          return [
            controller.buildAction(
              context: context,
              task: 'hrUnits',
              icon: Icons.apartment,
              baseTooltip: 'Update units from HR DB',
              menuLabel: 'Sync HR units',
              hidePriority: 1,
              errorDetail: (_) => 'HR offline',
              runTask: () async {
                throw Exception('boom');
              },
            ),
          ];
        },
      );

      await tester.tap(
        find.byKey(const ValueKey('admin-sync-toolbar-hrUnits')),
      );
      await tester.pumpAndSettle();

      final toolbarButton = tester.widget<IconButton>(
        find.byKey(const ValueKey('admin-sync-toolbar-hrUnits')),
      );
      expect(toolbarButton.tooltip, contains('Update units from HR DB'));
      expect(toolbarButton.tooltip, contains('Last result: error'));
      expect(toolbarButton.tooltip, contains('HR offline'));
      expect(toolbarButton.tooltip, isNot(contains('boom')));

      final icon = tester.widget<Icon>(
        find.byKey(const ValueKey('admin-sync-toolbar-icon-hrUnits')),
      );
      expect(
        icon.color,
        equals(ThemeData(useMaterial3: false).colorScheme.error),
      );
    });

    testWidgets('shows a labeled overflow row and runs task from the menu', (
      tester,
    ) async {
      var runCount = 0;

      await _pumpToolbar(
        tester,
        width: 48,
        itemBuilder: (context, controller) {
          return [
            controller.buildAction(
              context: context,
              task: 'hrUsers',
              icon: Icons.group,
              baseTooltip: 'Update users from HR DB',
              menuLabel: 'Sync HR users',
              hidePriority: 1,
              runTask: () async {
                runCount++;
              },
            ),
          ];
        },
      );

      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();

      expect(find.text('Sync HR users'), findsOneWidget);

      await tester.tap(find.text('Sync HR users'));
      await tester.pumpAndSettle();

      expect(runCount, 1);
    });

    testWidgets(
      'falls back to base tooltip as the overflow label when menuLabel is omitted',
      (tester) async {
        await _pumpToolbar(
          tester,
          width: 48,
          itemBuilder: (context, controller) {
            return [
              controller.buildAction(
                context: context,
                task: 'hrUnits',
                icon: Icons.apartment,
                baseTooltip: 'Update units from HR DB',
                hidePriority: 1,
                runTask: () async {},
              ),
            ];
          },
        );

        expect(find.byIcon(Icons.more_vert), findsOneWidget);
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();

        expect(find.text('Update units from HR DB'), findsOneWidget);
      },
    );
    testWidgets(
      'HR progress blocks duplicate and sibling taps even before rebuild',
      (tester) async {
        final pending = Completer<String?>();
        var users = 0;
        var units = 0;
        await _pumpToolbar(
          tester,
          width: 300,
          itemBuilder: (context, controller) {
            return controller.buildHrActions(
              context: context,
              syncUsers: () {
                users++;
                return pending.future;
              },
              syncUnits: () async {
                units++;
                return null;
              },
            );
          },
        );
        final userButton = find.byKey(
          const ValueKey('admin-sync-toolbar-hrUsers'),
        );
        final unitButton = find.byKey(
          const ValueKey('admin-sync-toolbar-hrUnits'),
        );
        final runUsers = tester.widget<IconButton>(userButton).onPressed!;
        final runUnits = tester.widget<IconButton>(unitButton).onPressed!;
        runUsers();
        runUsers();
        runUnits();
        await tester.pump();
        expect(users, 1);
        expect(units, 0);
        expect(
          find.byKey(const ValueKey('admin-sync-toolbar-progress-hrUsers')),
          findsOneWidget,
        );
        expect(tester.widget<IconButton>(userButton).tooltip, 'Working...');
        expect(tester.widget<IconButton>(unitButton).onPressed, isNull);
        expect(
          tester.widget<IconButton>(unitButton).tooltip,
          'Another update is in progress',
        );
        pending.complete(null);
        await tester.pumpAndSettle();
        await tester.tap(unitButton);
        await tester.pumpAndSettle();
        expect(units, 1);
        expect(
          tester.widget<IconButton>(userButton).tooltip,
          contains('Last result: success'),
        );
      },
    );

    testWidgets(
      'a failed HR import can be retried from the menu without exposing the exception',
      (tester) async {
        var attempts = 0;
        await _pumpToolbar(
          tester,
          width: 48,
          itemBuilder: (context, controller) {
            return controller.buildHrActions(
              context: context,
              syncUsers: () async {
                if (++attempts == 1) throw StateError('private details');
                return null;
              },
              syncUnits: () async => null,
            );
          },
        );
        Future<void> openMenu() async {
          await tester.tap(find.byIcon(Icons.more_vert));
          await tester.pumpAndSettle();
        }

        final tooltip = find.byKey(
          const ValueKey('admin-sync-menu-tooltip-hrUsers'),
        );
        await openMenu();
        expect(find.text('Sync HR units'), findsOneWidget);
        await tester.tap(find.text('Sync HR users'));
        await tester.pumpAndSettle();
        await openMenu();
        final message = tester.widget<Tooltip>(tooltip).message;
        expect(message, contains('Last result: error'));
        expect(message, isNot(contains('private details')));
        await tester.tap(find.text('Sync HR users'));
        await tester.pumpAndSettle();
        await openMenu();
        expect(
          tester.widget<Tooltip>(tooltip).message,
          contains('Last result: success'),
        );
        expect(attempts, 2);
      },
    );
  });
}

Future<void> _pumpToolbar(
  WidgetTester tester, {
  required double width,
  required List<MetaActionItem> Function(BuildContext, SyncToolbarController)
  itemBuilder,
}) async {
  final controller = SyncToolbarController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        useMaterial3: false,
        splashFactory: NoSplash.splashFactory,
      ),
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => MetaToolbarActions(
              items: [
                MetaActionItem.icon(
                  icon: Icons.home,
                  label: 'Home',
                  onTap: () {},
                ),
                ...itemBuilder(context, controller),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
