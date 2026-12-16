part of 'sync_toolbar.dart';

/// Default manual backup policy. Override for servers with different limits.
const backupLimitMessage =
    'Manual backups are limited to 3 in 5 minutes and 20 in 24 hours.|'
    'Chỉ được sao lưu thủ công 3 lần trong 5 phút và 20 lần trong 24 giờ.|'
    'Можно запустить не более 3 резервных копий за 5 минут и 20 за 24 часа.';

/// Optional manual backup action. The app supplies the authenticated API.
const backupSyncButton = SyncToolbarButton(
  task: 'backup',
  icon: Icons.backup_outlined,
  tooltip:
      'Run ad-hoc backup now|Chạy sao lưu thủ công ngay|Запустить разовый бэкап сейчас',
  menuLabel: 'Backup now|Sao lưu ngay|Запустить бэкап',
  workingMessage:
      'Requesting backup…|Đang yêu cầu sao lưu…|Запрашивается резервная копия…',
  successMessage:
      'Backup queued|Đã xếp hàng sao lưu|Резервное копирование поставлено в очередь',
  hidePriority: 180,
);
