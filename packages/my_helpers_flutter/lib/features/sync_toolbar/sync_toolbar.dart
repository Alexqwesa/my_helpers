import 'dart:async';

import 'package:dynamic_toolbar_actions/meta_toolbar_actions.dart';
import 'package:flutter/material.dart';
import 'package:my_helpers_flutter/features/aloc.dart';
import 'package:my_helpers_flutter/features/app_diagnostics.dart';
import 'package:my_helpers_flutter/features/notification_service.dart';

part 'hr_sync.dart';
part 'sync_interval_tile.dart';
part 'sync_toolbar_button.dart';

/// Listen to one controller per group of mutually exclusive toolbar actions.
/// The app owns the controller's lifetime and supplies the operations.
class SyncToolbarController extends ChangeNotifier {
  final _results = <String, ({bool ok, String? detail})>{};
  String? _running;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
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
    final theme = Theme.of(context);
    final running = _running == task;
    final enabled = _running == null;
    final result = _results[task];
    final label = menuLabel ?? baseTooltip;
    final color = switch (result?.ok) {
      true => theme.colorScheme.primary,
      false => theme.colorScheme.error,
      null => null,
    };
    final failed = context.aloc(
      'Last result: error|Kết quả gần nhất: lỗi|Последний результат: ошибка',
    );
    var tooltip = baseTooltip;
    if (running) {
      tooltip = context.aloc('Working...|Đang thực hiện...|Выполняется...');
    } else if (!enabled) {
      tooltip = context.aloc(
        'Another update is in progress|Đang có thao tác cập nhật khác|Уже выполняется другая операция',
      );
    } else if (result != null) {
      final status = result.ok
          ? context.aloc(
              'Last result: success|Kết quả gần nhất: thành công|Последний результат: успешно',
            )
          : failed;
      tooltip = [baseTooltip, status, ?result.detail].join('\n');
    }

    Future<void> run() async {
      // A second tap can arrive before the disabled buttons are rebuilt.
      if (_disposed || _running != null || !context.mounted) return;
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
        _running = null;
        if (!_disposed) notifyListeners();
      }
    }

    Widget statusIcon(String location) {
      final prefix = 'admin-sync-$location';
      if (running) {
        return SizedBox.square(
          key: ValueKey('$prefix-progress-$task'),
          dimension: 20,
          child: const CircularProgressIndicator(strokeWidth: 2),
        );
      }
      return Icon(
        icon,
        key: ValueKey('$prefix-icon-$task'),
        color: color ?? (enabled ? null : theme.disabledColor),
      );
    }

    return MetaActionItem.widget(
      IconButton(
        key: ValueKey('admin-sync-toolbar-$task'),
        tooltip: tooltip,
        onPressed: enabled ? run : null,
        icon: statusIcon('toolbar'),
      ),
      label: label,
      tooltip: tooltip,
      menuIcon: icon,
      menuWidget: Tooltip(
        key: ValueKey('admin-sync-menu-tooltip-$task'),
        message: tooltip,
        child: SizedBox(
          key: ValueKey('admin-sync-menu-$task'),
          width: 220,
          child: Row(
            children: [
              statusIcon('menu'),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: enabled ? null : theme.disabledColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      onTap: enabled ? run : null,
      enabled: enabled,
      toolbarWidth: toolbarWidth,
      hidePriority: hidePriority,
    );
  }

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
