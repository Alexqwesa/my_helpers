import 'dart:async';

import 'package:dynamic_toolbar_actions/meta_toolbar_actions.dart';
import 'package:flutter/material.dart';
import 'package:my_helpers_flutter/features/aloc.dart';
import 'package:my_helpers_flutter/features/app_diagnostics.dart';
import 'package:my_helpers_flutter/features/notification_service.dart';

part 'backup_sync.dart';
part 'hr_sync.dart';
part 'sync_interval_tile.dart';
part 'sync_monitor.dart';
part 'sync_toolbar_button.dart';

typedef _ActionPresentation = ({
  bool enabled,
  String tooltip,
  String? countdown,
  List<String> timing,
  Widget icon,
});

/// Listen to one controller per group of mutually exclusive toolbar actions.
/// The app owns the controller's lifetime and supplies the operations.
class SyncToolbarController extends ChangeNotifier {
  SyncToolbarController({
    Future<List<SyncTaskState>> Function()? syncState,
    DateTime Function()? clock,
    Duration pollInterval = const Duration(seconds: 5),
  }) : assert(pollInterval > Duration.zero) {
    if (syncState != null) {
      _monitor = _SyncMonitor(syncState, pollInterval, clock ?? DateTime.now, (
        changed,
      ) {
        for (final task in changed) {
          _results.remove(task);
        }
        notifyListeners();
      });
      unawaited(refreshState());
    }
  }

  _SyncMonitor? _monitor;
  final _labels = <String, String>{};
  bool get _busy => _running != null || (_monitor?.busy ?? false);

  Future<void> refreshState() async => _monitor?.refresh();

  final _results = <String, ({bool ok, String? detail})>{};
  String? _running;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _monitor?.dispose();
    super.dispose();
  }

  _ActionPresentation _presentation(
    BuildContext context,
    String task,
    String baseTooltip,
    IconData icon,
    String location,
  ) {
    final theme = Theme.of(context);
    final remote = _monitor?.states[task];
    final running = _running == task || remote?.status == 'running';
    final left = _monitor?.remaining(task);
    final enabled = !_busy && left == null;
    final countdown = left == null ? null : _cooldownText(context, left);
    final result =
        _results[task] ??
        (remote == null || remote.status == 'idle'
            ? null
            : (ok: remote.status == 'success', detail: null));
    final color = switch (result?.ok) {
      true => theme.colorScheme.primary,
      false => theme.colorScheme.error,
      null => null,
    };
    final failed = context.aloc(
      'Last result: error|Kết quả gần nhất: lỗi|Последний результат: ошибка',
    );
    var tooltip = baseTooltip;
    if (_monitor?.unavailable ?? false) {
      tooltip = _unavailableText(context);
    } else if (_monitor?.loading ?? false) {
      tooltip = context.aloc(
        'Checking status…|Đang kiểm tra trạng thái…|Проверка состояния…',
      );
    } else if (running) {
      tooltip = context.aloc('Working...|Đang thực hiện...|Выполняется...');
      if (remote?.status == 'running') {
        tooltip = [
          baseTooltip,
          tooltip,
          _taskTime(context, remote!),
        ].join('\n');
      }
    } else if (_busy) {
      tooltip = context.aloc(
        'Another update is in progress|Đang có thao tác cập nhật khác|Уже выполняется другая операция',
      );
    } else if (result != null) {
      final status = result.ok
          ? context.aloc(
              'Last result: success|Kết quả gần nhất: thành công|Последний результат: успешно',
            )
          : failed;
      tooltip = [
        baseTooltip,
        status,
        ?result.detail,
        if (remote != null && !_results.containsKey(task))
          _taskTime(context, remote),
      ].join('\n');
    }
    final monitor = _monitor;
    final timing = monitor != null && !monitor.loading && !monitor.unavailable
        ? _timingLines(context, remote)
        : const <String>[];
    tooltip = [tooltip, ?countdown, ...timing].join('\n');
    final prefix = 'admin-sync-$location';
    return (
      enabled: enabled,
      tooltip: tooltip,
      countdown: countdown,
      timing: timing,
      icon: running
          ? SizedBox.square(
              key: ValueKey('$prefix-progress-$task'),
              dimension: 20,
              child: const CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              icon,
              key: ValueKey('$prefix-icon-$task'),
              color: enabled ? color : theme.disabledColor,
            ),
    );
  }

  /// [task] is a stable, unique key in this group. [errorDetail] may supply
  /// public text for the tooltip and notification. Raw exceptions are never logged.
  MetaActionItem buildAction({
    required BuildContext context,
    required String task,
    required IconData icon,
    required String baseTooltip,
    required Future<void> Function() runTask,
    String? menuLabel,
    String? Function(Object)? errorDetail,
    int hidePriority = 100,
    double toolbarWidth = 48,
  }) {
    final label = menuLabel ?? baseTooltip;
    _labels[task] = label;
    final failed = context.aloc(
      'Last result: error|Kết quả gần nhất: lỗi|Последний результат: ошибка',
    );

    Future<void> run() async {
      // A second tap can arrive before the disabled buttons are rebuilt.
      if (_disposed ||
          _busy ||
          _monitor?.remaining(task) != null ||
          !context.mounted) {
        return;
      }
      _running = task;
      notifyListeners();
      try {
        await runTask();
        _results[task] = (ok: true, detail: null);
      } on Object catch (error, stack) {
        AppDiagnostics.recordException(
          error,
          stack,
          event: 'sync_toolbar.failed',
        );
        _results[task] = (ok: false, detail: errorDetail?.call(error));
        if (!_disposed && context.mounted) {
          final detail = _results[task]?.detail;
          showErrorNotification('$label\n${detail ?? failed}', log: false);
        }
      } finally {
        if (!_disposed) await refreshState();
        _running = null;
        if (!_disposed) notifyListeners();
      }
    }

    final monitor = _monitor;
    final initial = _presentation(context, task, baseTooltip, icon, 'toolbar');

    Widget toolbarButton(_ActionPresentation state) {
      return IconButton(
        key: ValueKey('admin-sync-toolbar-$task'),
        tooltip: state.tooltip,
        onPressed: state.enabled ? run : null,
        icon: state.icon,
      );
    }

    Widget menuItem(BuildContext menuContext) {
      final state = _presentation(menuContext, task, baseTooltip, icon, 'menu');
      final theme = Theme.of(menuContext);
      final child = Tooltip(
        key: ValueKey('admin-sync-menu-tooltip-$task'),
        message: state.tooltip,
        child: SizedBox(
          key: ValueKey('admin-sync-menu-$task'),
          width: 220,
          child: Row(
            children: [
              state.icon,
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: state.enabled ? null : theme.disabledColor,
                      ),
                    ),
                    if (state.countdown case final countdown?)
                      Text(countdown, style: theme.textTheme.bodySmall),
                    for (final line in state.timing)
                      Text(line, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      if (monitor == null) return child;
      // PopupMenuItem captures enabled/onTap when opened. Use an inline
      // entry so a new snapshot or elapsed deadline also updates an open menu.
      return InkWell(
        onTap: state.enabled
            ? () {
                Navigator.of(menuContext).pop();
                unawaited(run());
              }
            : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: kMinInteractiveDimension,
          ),
          child: child,
        ),
      );
    }

    return MetaActionItem.widget(
      monitor == null || initial.countdown == null
          ? toolbarButton(initial)
          : ListenableBuilder(
              listenable: monitor.ticks,
              builder: (context, _) => toolbarButton(
                _presentation(context, task, baseTooltip, icon, 'toolbar'),
              ),
            ),
      label: label,
      tooltip: initial.tooltip,
      menuIcon: icon,
      menuWidget: monitor == null
          ? menuItem(context)
          : ListenableBuilder(
              listenable: Listenable.merge([this, monitor.ticks]),
              builder: (context, _) => menuItem(context),
            ),
      onTap: monitor == null && initial.enabled ? run : null,
      enabled: initial.enabled,
      toolbarWidth: toolbarWidth,
      hidePriority: hidePriority,
    );
  }

  String _unavailableText(BuildContext context) => context.aloc(
    'Sync status unavailable. Retrying…|Không thể tải trạng thái đồng bộ. Đang thử lại…|Статус синхронизации недоступен. Повторная попытка…',
  );

  /// Place below the toolbar so admins can see jobs hidden in its overflow.
  Widget buildActivity(BuildContext context) {
    final monitor = _monitor;
    if (monitor == null) return const SizedBox.shrink();
    if (monitor.unavailable) {
      return TextButton.icon(
        onPressed: refreshState,
        icon: const Icon(Icons.refresh),
        label: Text(_unavailableText(context)),
      );
    }
    final active = monitor.states.values.where((s) => s.status == 'running');
    if (active.isEmpty) return const SizedBox.shrink();
    final running = context.aloc('Running|Đang chạy|Выполняется');
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        child: Text(
          [
            for (final state in active)
              '$running · ${_labels[state.task] ?? state.task} · ${_taskTime(context, state)}',
          ].join('\n'),
        ),
      ),
    );
  }

  MetaActionItem buildBackupAction({
    required BuildContext context,
    required Future<bool> Function() runBackup,
    SyncToolbarButton button = backupSyncButton,
    Duration timeout = const Duration(minutes: 30),
    String? Function(Object)? errorDetail,
  }) => buildButton(
    context: context,
    button: button,
    runTask: () async {
      if (!await runBackup().timeout(timeout)) {
        throw StateError('Backup declined');
      }
      return null;
    },
    errorDetail: errorDetail,
  );

  /// Build a reusable button configuration with an app-owned operation.
  /// An optional string result replaces the configured success message.
  MetaActionItem buildButton({
    required BuildContext context,
    required SyncToolbarButton button,
    required SyncOperation runTask,
    String? Function(Object)? errorDetail,
  }) {
    final working = button.workingMessage;
    final success = button.successMessage;
    final workingText = working == null ? null : context.aloc(working);
    final successText = success == null ? null : context.aloc(success);
    return buildAction(
      context: context,
      task: button.task,
      icon: button.icon,
      baseTooltip: context.aloc(button.tooltip),
      menuLabel: button.menuLabel == null
          ? null
          : context.aloc(button.menuLabel!),
      hidePriority: button.hidePriority,
      toolbarWidth: button.toolbarWidth,
      errorDetail: errorDetail,
      runTask: () async {
        if (workingText != null && workingText.isNotEmpty) {
          showWarningNotification(workingText, log: false);
        }
        final message = await runTask() ?? successText;
        if (!_disposed &&
            context.mounted &&
            message != null &&
            message.isNotEmpty) {
          showOkNotification(message);
        }
      },
    );
  }

  /// By default, show each connected action. An explicit list controls order
  /// and selection. Direct callbacks take precedence over the standard API.
  List<MetaActionItem> buildHrActions({
    required BuildContext context,
    HrSyncApi? adminHrImporter,
    List<SyncToolbarButton>? buttons,
    SyncOperation? syncUsers,
    SyncOperation? syncUnits,
    FutureOr<void> Function()? onUsersSynced,
    FutureOr<void> Function()? onUnitsSynced,
    String? Function(Object)? errorDetail,
  }) {
    final items = <MetaActionItem>[];
    final seen = <String>{};
    for (final button
        in buttons ?? const [HrSyncButtons.users, HrSyncButtons.units]) {
      final task = button.task;
      if (!seen.add(task)) throw ArgumentError('Duplicate HR action: $task');
      final (override, onSynced) = switch (task) {
        'hrUsers' => (syncUsers, onUsersSynced),
        'hrUnits' => (syncUnits, onUnitsSynced),
        _ => throw ArgumentError('Unknown HR action: $task'),
      };
      final operation = override ?? adminHrImporter?._operation(task);
      if (operation == null) {
        if (buttons == null) continue;
        throw ArgumentError('Missing callback for $task');
      }
      items.add(
        buildButton(
          context: context,
          button: button,
          errorDetail: errorDetail,
          runTask: () async {
            final summary = await operation();
            if (!_disposed && context.mounted) await onSynced?.call();
            return summary;
          },
        ),
      );
    }
    return items;
  }
}
