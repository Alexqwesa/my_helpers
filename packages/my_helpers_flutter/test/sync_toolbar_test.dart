import 'dart:async';

import 'package:dynamic_toolbar_actions/meta_toolbar_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart';

void main() {
  tearDown(() => NotificationService.discardQueue(dismissCurrent: true));

  group('SyncToolbarController', () {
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
