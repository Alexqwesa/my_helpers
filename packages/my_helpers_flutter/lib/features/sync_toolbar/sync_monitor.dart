part of 'sync_toolbar.dart';

/// The transport returns only safe metadata. [startedBy] is an account ID,
/// or null for a scheduled job. The task matches [SyncToolbarButton.task].
typedef SyncTaskState = ({
  String task,
  String status,
  DateTime startedAt,
  DateTime? finishedAt,
  int? startedBy,
});

String _taskTime(BuildContext context, SyncTaskState state) {
  final id = state.startedBy;
  final who = id == null
      ? context.aloc('Scheduled|Theo lịch|По расписанию')
      : context.aloc('Admin #$id|Quản trị viên #$id|Администратор №$id');
  final time = state.startedAt.toLocal().toString().split('.').first;
  return '$who · $time';
}

/// An optional live view of the server. Keep polling scoped to the screen.
class _SyncMonitor {
  _SyncMonitor(this.fetch, this.interval, this.onChange);
  final Future<List<SyncTaskState>> Function() fetch;
  final Duration interval;
  final void Function(Set<String> changed) onChange;
  Timer? _timer;
  int _revision = 0;
  bool _disposed = false;
  bool loading = true;
  bool unavailable = false;
  Map<String, SyncTaskState> states = const {};

  bool get busy =>
      loading || unavailable || states.values.any((s) => s.status == 'running');

  Future<void> refresh() async {
    if (_disposed) return;
    _timer?.cancel();
    final revision = ++_revision;
    try {
      final rows = await fetch().timeout(const Duration(seconds: 15));
      if (revision != _revision || _disposed) return;
      final next = {for (final row in rows) row.task: row};
      final changed = {...states.keys, ...next.keys}
        ..removeWhere((key) => states[key] == next[key]);
      final notify = loading || unavailable || changed.isNotEmpty;
      states = next;
      loading = false;
      unavailable = false;
      if (notify) onChange(changed);
    } on Object catch (error, stack) {
      if (revision != _revision || _disposed || unavailable) return;
      AppDiagnostics.recordException(
        error,
        stack,
        event: 'sync_toolbar.status_unavailable',
      );
      loading = false;
      unavailable = true;
      onChange({});
    } finally {
      if (revision == _revision && !_disposed) {
        _timer = Timer(interval, refresh);
      }
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }
}
