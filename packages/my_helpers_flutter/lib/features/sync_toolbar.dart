import 'package:dynamic_toolbar_actions/meta_toolbar_actions.dart';
import 'package:flutter/material.dart';
import 'package:my_helpers_flutter/features/aloc.dart';
import 'package:my_helpers_flutter/features/app_diagnostics.dart';
import 'package:my_helpers_flutter/features/notification_service.dart';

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
  /// public text for the tooltip only. Raw exceptions are never logged.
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
          showErrorNotification('$label\n$failed', log: false);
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

  /// The callbacks refresh app data and may return a public import summary.
  /// Throw on failure so that both the menu and toolbar reflect the outcome.
  List<MetaActionItem> buildHrActions({
    required BuildContext context,
    required Future<String?> Function() syncUsers,
    required Future<String?> Function() syncUnits,
  }) {
    final working = context.aloc(
      'Executing task, please wait...|Đang thực hiện tác vụ, vui lòng đợi...|Выполняется задача, пожалуйста, подождите...',
    );
    Future<void> sync(
      Future<String?> Function() operation,
      String success,
    ) async {
      showWarningNotification(working, log: false);
      final summary = await operation();
      if (!_disposed && context.mounted) {
        showOkNotification(summary ?? success);
      }
    }

    final usersUpdated = context.aloc(
      'Users updated successfully|Cập nhật thành công|Пользователи успешно обновлены',
    );
    final unitsUpdated = context.aloc(
      'Units updated successfully|Cập nhật đơn vị thành công|Подразделения успешно обновлены',
    );
    return [
      buildAction(
        context: context,
        task: 'hrUsers',
        icon: Icons.group,
        baseTooltip: context.aloc(
          'Update users from HR DB|Cập nhật người dùng từ CSDL Nhân sự|Обновить пользователей из кадровой БД',
        ),
        menuLabel: context.aloc(
          'Sync HR users|Đồng bộ người dùng HR|Синхронизировать HR пользователей',
        ),
        hidePriority: 175,
        runTask: () => sync(syncUsers, usersUpdated),
      ),
      buildAction(
        context: context,
        task: 'hrUnits',
        icon: Icons.apartment,
        baseTooltip: context.aloc(
          'Update Units from HR DB|Cập nhật đơn vị từ CSDL Nhân sự|Обновить подразделения из кадровой БД',
        ),
        menuLabel: context.aloc(
          'Sync HR units|Đồng bộ đơn vị HR|Синхронизировать HR подразделения',
        ),
        hidePriority: 170,
        runTask: () => sync(syncUnits, unitsUpdated),
      ),
    ];
  }
}
