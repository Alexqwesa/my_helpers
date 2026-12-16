part of 'sync_toolbar.dart';

/// Typed method references from the application's adminHrImporter client.
/// Bind only the endpoints in use. A void result uses the preset success text.
class HrSyncApi {
  const HrSyncApi({
    this.importUsersFromMssql,
    this.importUnitsFromMssql,
    this.defaultRole = 'user',
    this.timeout = const Duration(minutes: 5),
  });

  final Future<Object?> Function({required String defaultRole})?
  importUsersFromMssql;
  final Future<Object?> Function()? importUnitsFromMssql;
  final String defaultRole;
  final Duration timeout;

  SyncOperation? _operation(String task) {
    final users = importUsersFromMssql;
    final units = importUnitsFromMssql;
    final Future<Object?> Function()? call = switch (task) {
      'hrUsers' when users != null => () => users(defaultRole: defaultRole),
      'hrUnits' => units,
      _ => null,
    };
    if (call == null) return null;
    return () async {
      final result = await call().timeout(timeout);
      return result is String ? result : null;
    };
  }
}

/// Optional presets. Use [SyncToolbarButton.copyWith] for local overrides.
abstract final class HrSyncButtons {
  static const _working =
      'Executing task, please wait...|Đang thực hiện tác vụ, vui lòng đợi...|Выполняется задача, пожалуйста, подождите...';

  static const users = SyncToolbarButton(
    task: 'hrUsers',
    icon: Icons.group,
    tooltip:
        'Update users from HR DB|Cập nhật người dùng từ CSDL Nhân sự|Обновить пользователей из кадровой БД',
    menuLabel:
        'Sync HR users|Đồng bộ người dùng HR|Синхронизировать HR пользователей',
    workingMessage: _working,
    successMessage:
        'Users updated successfully|Cập nhật thành công|Пользователи успешно обновлены',
    hidePriority: 175,
  );

  static const units = SyncToolbarButton(
    task: 'hrUnits',
    icon: Icons.apartment,
    tooltip:
        'Update Units from HR DB|Cập nhật đơn vị từ CSDL Nhân sự|Обновить подразделения из кадровой БД',
    menuLabel:
        'Sync HR units|Đồng bộ đơn vị HR|Синхронизировать HR подразделения',
    workingMessage: _working,
    successMessage:
        'Units updated successfully|Cập nhật đơn vị thành công|Подразделения успешно обновлены',
    hidePriority: 170,
  );
}
