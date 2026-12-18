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
   localized text from `errorDetail` for notifications, tooltips and the
   selectable Info dialog. These details are local to the requesting screen.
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

## Restore job state and show live activity

Use the same controller for the toolbar, overflow menu and dialogs.
Scope it to the admin screen so disposal stops the poller. Only start the
poller for an authorized admin.

```dart
final syncProvider = ChangeNotifierProvider.autoDispose((ref) {
  final admin = ref.watch(clientProvider).admin;
  return SyncToolbarController(syncState: admin.sync_state);
});

// In build, create the items before the activity row so labels are available.
final sync = ref.watch(syncProvider);
final admin = ref.watch(clientProvider).admin;
final limit = context.aloc(backupLimitMessage);
final backup = sync.buildBackupAction(
  context: context,
  runBackup: admin.runBackup,
  errorDetail: (e) => e is PException && e.statusCode == 429 ? limit : null,
);
```

Add `backup` to the toolbar items only when this app supports manual backups.
Override its presentation with `button: backupSyncButton.copyWith(...)`.
Keep the admin screen compact. The controls show who started a running job in
their tooltip, overflow entry and Info dialog. No activity or schedule row is
needed below the toolbar. Call `sync.refreshState()` on
manual refresh. The controller reads immediately, after each action and
every five seconds by default. Change `pollInterval` for another cadence.
A failed read blocks new starts and offers retry. Omit `syncState` for
a standalone toolbar that has no server.

Expose `admin.sync_state()` as an admin-only Serverpod method. Return a list
of [SyncTaskState](sync_monitor.dart) records containing a stable `task`,
`status` (`idle`, `running`, `success`, `error`), nullable numeric `startedBy`
(null for a scheduled job) and nullable UTC times `startedAt`, `finishedAt`,
`lastSuccessAt`, `nextScheduledAt` and `nextAllowedAt`. Include each field in
generated clients and test doubles even when its value is null.

- Keep the last successful completion across starts, failures and expired
  runs. For older successful snapshots, use the saved finish time. Return
  null for missing history. Never substitute an attempt's start time.
- Read the next automatic run from the scheduler. For HR users use the
  persisted `hr.users.schedule` due time. Publish the earlier of the pending
  linked and extra runs for `hrUnits`. After claiming the linked run, show the
  next cycle or the next extra run. Include an `idle` row with null `startedAt` before
  the first attempt. Manual-only actions have null `nextScheduledAt`.
- Read known automatic identifiers from Serverpod's `FutureCallEntry`.
  Ignore past queue entries and ad hoc requests. SIMOPS queues one weekly
  step at a time. Project the remaining hourly steps from that entry and
  use the scheduler's weekly start for steps already completed.
- The toolbar shows both timestamps in local time. Test a failed retry,
  an initial schedule and an open overflow menu receiving a new snapshot.

Return the next permitted start for each task from the server's actual
reservation, including failed and scheduled starts. Use null when the
limit has expired or the quota still has room. Keep `status` independent.
A running job blocks the group. A cooldown disables only its own task.
The toolbar updates the countdown in the tooltip and open overflow menu
locally, without increasing polling frequency. Use the controller's `clock`
parameter in widget tests.

Use the same keys as the buttons. Save one row per task in `app_settings`
under `sync.job.<task>`. Reserve the limit and publish the start in a short
transaction before external work. Complete that same run on success or
failure. Reject duplicate starts without erasing earlier results. Expire
orphaned runs after an hour. Never include exception text or backup contents.

## Track manual backups

Use `admin.runBackup()` with the existing `BackupAdhocFutureCall.runNow`.
A true result only confirms queuing. Keep `backup` running until the
housekeeping callback for policy `adhoc` records the agent result. Leave
daily, weekly and monthly callbacks independent. Save their successful
completion separately, so they cannot finish a concurrent manual job.
Return the latest successful completion across both kinds of backup and
the earliest upcoming daily, weekly or monthly backup.

Reject a second active backup. The default `ManualBackups` limits are **3
starts per rolling 5 minutes** and **20 per rolling 24 hours**, across
admins in one server process. Reserve before enqueue, count failures and
return `PException(statusCode: 429)` on rejection. These counters reset at
restart. For each full window, add its duration to the corresponding
oldest counted start (third or twentieth most recent). Publish the later
active deadline as `backup.nextAllowedAt` in the backup task record.
Use the same calculation for admission. If you change the server limits,
supply matching localized feedback.
Test with a fake clock and enqueue callback. Never trigger a live backup to
check the button.

## Configure the action menu

A primary click runs the original callback. Right-click or long-press an icon
or overflow entry to open [the menu](sync_action_menu.dart). A focused button
also accepts Shift+F10. Keep **Run now** subject to the same guard as the
primary action. **Info** and **Schedule** stay available during cooldowns.

Pass an editable schedule only when the caller has permission and the
server provides both operations. For HR, add both schedule arguments
to `buildHrActions`.

```dart
userSchedule: SyncSchedule.hrUsers(
  getUserSyncIntervalHours: importer.getUserSyncIntervalHours,
  setUserSyncIntervalHours: importer.setUserSyncIntervalHours,
),
unitSchedule: SyncSchedule.hrUnits(
  getUnitSyncIntervalHours: importer.getUnitSyncIntervalHours,
  setUnitSyncIntervalHours: importer.setUnitSyncIntervalHours,
),
```

For another operation, pass `SyncSchedule(label: ..., loadHours: ...,
saveHours: ...)` as `unitSchedule` or as `schedule` on `buildAction`,
`buildButton` or `buildBackupAction`. The editor loads the actual value
on demand, retries failed reads and saves, and refreshes the shared snapshot
after a successful edit. Both callbacks return `Future<int>`. The setter
takes one integer and returns the saved value. Without an editor, show the
server-controlled schedule or the manual-only status. Keep `SyncIntervalTile`
for standalone settings pages.

For backup calendars, implement `SyncScheduleEditor.edit(context)` in the
app and pass that editor as `schedule` to `buildBackupAction`. Return true
only after the server saves changes. Load on demand, offer retry and keep
the editor open on failure. Preserve daily, weekly and monthly policies and
label their time zone. Save only the schedule and recurring queue entries.
Keep manual backups, their limits and completion callbacks independent.
An older worker finishing after an edit must use the latest settings when
it reschedules. Never register a second handler for the same job.

## Schedule units before users

Apply the pairing within each source, including HR and Svodka. Every
scheduled user import requires a unit sync **five minutes earlier**. The
unit checkbox is checked by default. Unchecking it enables an additional
interval and leaves the pre-user run mandatory. Checking it again removes
only the extra runs. Manual buttons still run only the selected task.

For other sources use the same checkbox on the unit button, for example

```dart
schedule: SyncSchedule.unitsBeforeUsers(
  label: 'Automatic Svodka unit sync|Tự động đồng bộ đơn vị Svodka|Автосинхронизация подразделений Сводки',
  loadHours: svodka.getUnitSyncIntervalHours,
  saveHours: svodka.setUnitSyncIntervalHours,
),
```

Use a separate schedule row and the matching guarded operations per source
(`hrUnits` with `hrUsers`, `svodkaUnits` with `svodkaUsers`). Keep role sync
independent. When splitting a weekly chain, remove its old unit and user
steps to avoid duplicate runs. Preserve existing user due times on upgrade.

Keep these methods on the existing Serverpod `AdminHrImporterEndpoint`.
Its `requireLogin` and `requiredScopes` already cover the new methods.

- `getUserSyncIntervalHours(Session session)` returns the saved interval or
  **168** for a new installation. `setUserSyncIntervalHours(Session session,
  int hours)` accepts **4 through 168** inclusive. Reject out-of-range values
  with `PException(statusCode: 400)` on the server as well as in the dialog.
- Store the interval and next UTC run together in `app_settings` under
  `hr.users.schedule`. A changed value schedules the next run one interval
  from the save. Re-saving the same interval leaves the due time alone.
  A settings write must never open an external connection.
- `getUnitSyncIntervalHours` returns **0** for linked runs only, including
  old settings. `setUnitSyncIntervalHours` accepts 0 or **4–168** whole hours.
  Store the extra deadline independently. A user interval edit must move its
  linked run without resetting the extra interval.
- Register one Serverpod `UserSyncJob` for the pair. Claim steps in a short
  transaction before external work. Merge coincident unit runs. For a late
  poll, run units first and move users back to keep the five-minute gap.
  Persist successful preparation across restarts. Skip users if preparation
  fails and ignore stale completions after an edit. Use the manual import
  guards for both tasks and never reset a cooldown on save.
- Test the default checkbox and extra runs, merging, rescheduling, restarts,
  failed units, unauthorized writes, and live next-run timestamps with
  synthetic data and an injected clock.
- Regenerate the Serverpod client, dispatchers, endpoint test tools and
  Riverpod bindings. Include a migration when adding `app_settings`.

## Limit manual sync requests at the server

Apply a fixed **one start per five minutes per operation** across all admins
using the same application database. Changing the automatic interval never
changes or resets this limit. Route scheduled and manual runs through the
same guard. Read `sync.start.<task>` alongside `sync.job.<task>` and add the
guard's five minutes to the reservation timestamp to get `nextAllowedAt`.
Do not calculate it from completion time.

| Serverpod method | Shared reservation key |
| --- | --- |
| `adminHrImporter.importUsersFromMssql` and legacy `mssql.importUsersFromMssql` | `sync.start.hrUsers` |
| `adminHrImporter.importUnitsFromMssql` and legacy `mssql.importUnitsFromMssql` | `sync.start.hrUnits` |
| `adminSvodkaImporter.importUsersFromMssql` | `sync.start.svodkaUsers` |
| `adminSvodkaImporter.importUnitsFromMssql` | `sync.start.svodkaUnits` |
| `adminSvodkaImporter.syncUserRoles` | `sync.start.svodkaRoles` |
| `admin.rebuildAllUserScopes` | `sync.start.userScopes` |
| `admin.restoreRecentWorkerListFromSimops` | `sync.start.restoreRecentWorkers` |

Reserve the slot once at the common entry point **before opening MSSQL**.
Use a unique settings key and a PostgreSQL conditional upsert. Insert on
first use, or update the timestamp only when the previous start is at least
300 seconds old. Use the database clock and `RETURNING` to identify the
winner. Keep the timestamp even if the external request fails.

When no row was returned, throw `PException(statusCode: 429)`. Map that
code to a localized retry message in `errorDetail`. Skip success messages,
automatic retries and cache refresh on rejection. Prevent raw SQL or bulk
write helpers from becoming additional remote import routes.

## Verify

From `packages/my_helpers_flutter`, run
`flutter test test/sync_toolbar_test.dart test/sync_monitor_test.dart test/sync_action_menu_test.dart test/sync_interval_tile_test.dart`
before and after refactoring. Verify reload, independent deadlines, tooltip
updates and expiry while the overflow menu stays open. Cover selection, overrides, repeated
taps, errors, timeout and disposal in the helper. Use app tests for role
arguments, scope gating, safe feedback and cache invalidation. Use fake HR
rows and an injectable clock to test authorization, concurrent calls,
alias sharing, failed runs and the cooldown boundary without a live import.
