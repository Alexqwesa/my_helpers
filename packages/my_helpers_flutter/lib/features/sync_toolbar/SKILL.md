---
name: sync-toolbar
description: Add or change Flutter sync actions in my_helpers_flutter and consuming apps. Use for SyncToolbarController, MetaToolbarActions, custom buttons, HR user and unit imports, adminHrImporter bindings, or reviewing sync endpoint abuse protection.
---

# Sync toolbar

Read [the controller](sync_toolbar.dart), [button options](sync_toolbar_button.dart)
and [HR presets](hr_sync.dart) before changing their public API. Keep generated
clients, permissions, queries and refresh logic in the consuming app.

## Wire the screen

1. Import `package:my_helpers_flutter/my_helpers_flutter.dart` and
   `package:dynamic_toolbar_actions/meta_toolbar_actions.dart`. Configure
   `NotificationService.messengerKey` on the app.
2. Keep one `SyncToolbarController` per group of operations that must not overlap.
   Watch it with `ListenableBuilder` or a Riverpod `ChangeNotifierProvider`.
   Create it once and let its owner dispose it. Rebuild actions inside the listener.
3. Add the returned items to `MetaToolbarActions.items`. Use a unique, stable
   task name so the icon, tooltip and overflow menu share progress and results.
   Hide admin actions from callers without permission.
4. Supply plain text or `en|vi|ru` translations. Return a public summary or
   `null` for the configured success text. Throw on failure. Only return safe
   localized text from `errorDetail`, which appears in notifications and tooltips.
   Never pass through raw exceptions, SQL, credentials or user records.

For an arbitrary operation, use `buildButton` with an app callback.

```dart
controller.buildButton(
  context: context,
  button: const SyncToolbarButton(
    task: 'catalog',
    icon: Icons.sync,
    tooltip: 'Refresh catalog',
    successMessage: 'Catalog updated',
  ),
  runTask: () async {
    await catalog.refresh();
    return null;
  },
)
```

Use `buildAction` if the application already manages its own progress and
success notifications. Share the same controller with HR actions to block
concurrent taps across the group.

## Connect optional HR actions

Use the generated client's standard method names. Binding method references
keeps the helper independent of the transport and client package.

```dart
final importer = client.adminHrImporter;
final items = controller.buildHrActions(
  context: context,
  adminHrImporter: HrSyncApi(
    importUsersFromMssql: importer.importUsersFromMssql,
    importUnitsFromMssql: importer.importUnitsFromMssql,
  ),
  onUsersSynced: refreshUsers,
  onUnitsSynced: refreshUnits,
);
```

- Call `adminHrImporter.importUsersFromMssql(defaultRole: ...)` and
  `adminHrImporter.importUnitsFromMssql()`. The default role is `user`.
  Set `HrSyncApi(defaultRole: 'Customer', ...)` for a server that requires
  that role. Verify the server policy before choosing a value.
- Bind only the needed methods. With no `buttons` argument, all connected
  actions appear in users-then-units order. Pass `buttons: const []` to hide
  both. For units only, pass `buttons: const [HrSyncButtons.units]`.
  List each selected preset once and supply its operation.
- Use `buttons: [HrSyncButtons.units, HrSyncButtons.users.copyWith(icon:
  Icons.people_outline, menuLabel: 'Refresh staff')]` to reorder and customize.
  Override tooltip, labels, messages, width and hide priority with `copyWith`.
  Keep the preset task keys `hrUsers` and `hrUnits`.
- Bind a differently named method with the same signature directly. For a
  different signature, pass `syncUsers` or `syncUnits` returning
  `Future<String?>` to `buildHrActions`. Each overrides just its own method.
  Direct callbacks own their timeout. Standard methods use `HrSyncApi.timeout`
  (five minutes by default). A returned string overrides the success message.
- Refresh only affected data in `onUsersSynced` and `onUnitsSynced`. These run
  after success while the screen is mounted. Check mounted state again after
  additional awaits. A client timeout can leave the server job running.

## Review server protections

Apply these checks to **both** imports and every alternate or legacy route
that performs the same work. Review additional expensive actions such as
bulk updates, backups and restores before exposing them in the toolbar.

- Require authentication and check the appropriate admin scope on every
  endpoint. Allow only server-approved roles and derive privileges server-side.
  Keep SQL execution and raw bulk writers internal.
- Reject overlapping imports before opening a connection. Share the guard
  across clients and aliases. Reserve a per-operation cooldown before I/O
  so failures also count. Release the running lock in `finally`. A five-minute
  cooldown per import kind allows users and units to run in sequence.
- Return an explicit throttling error such as `PException(statusCode: 429)`
  and map it to safe retry guidance. Skip success feedback and refresh on
  rejection. Avoid automatic retries. Use shared, atomic coordination across
  workers when limits must survive restarts or span replicas.
- For Serverpod, regenerate the client, endpoint dispatch and test tools
  after contract changes. Check that the public protocol excludes internal
  methods. Regenerate provider bindings if the app uses them.

See OWASP guidance on [function-level authorization](https://owasp.org/API-Security/editions/2023/en/0xa5-broken-function-level-authorization/)
and [resource limits](https://owasp.org/API-Security/editions/2023/en/0xa4-unrestricted-resource-consumption/).

## Verify

Run `flutter test test/sync_toolbar_test.dart` from `packages/my_helpers_flutter`
before and after refactoring. Cover selection, overrides, overflow, repeated
taps, errors, timeout and disposal in the helper. Use app tests for role
arguments, scope gating, safe feedback and cache invalidation. Use fake HR
rows and an injectable clock to test authorization, concurrent calls,
alias sharing, failed runs and the cooldown boundary without a live import.
