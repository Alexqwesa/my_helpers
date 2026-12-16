part of 'sync_toolbar.dart';

/// The transport returns only safe metadata. [startedBy] is an account ID,
/// or null for a scheduled job. The task matches [SyncToolbarButton.task].
/// [nextAllowedAt] is the UTC end of this task's rate limit, or null when
/// its quota permits another start. Running jobs still take precedence.
/// A scheduled task with no attempts yet has status `idle` and no start time.
/// [lastSuccessAt] is the most recent successful completion, including earlier
/// runs. [nextScheduledAt] is the automatic due time, independent of cooldown.
typedef SyncTaskState = ({
  String task,
  String status,
  DateTime? startedAt,
  DateTime? lastSuccessAt,
  DateTime? nextScheduledAt,
  DateTime? finishedAt,
  int? startedBy,
  DateTime? nextAllowedAt,
});

String _taskTime(BuildContext context, SyncTaskState state) {
  final id = state.startedBy;
  final who = id == null
      ? context.aloc('Scheduled|Theo lịch|По расписанию')
      : context.aloc('Admin #$id|Quản trị viên #$id|Администратор №$id');
  final start = state.startedAt;
  return start == null ? who : '$who · ${_localTime(start)}';
}

String _localTime(DateTime time) => time.toLocal().toString().split('.').first;

List<String> _timingLines(BuildContext context, SyncTaskState? state) {
  final last = state?.lastSuccessAt;
  final next = state?.nextScheduledAt;
  final success = last == null
      ? context.aloc('No record|Chưa ghi nhận|Нет данных')
      : _localTime(last);
  final automatic = next == null
      ? context.aloc('Not scheduled|Chưa lên lịch|Не запланировано')
      : _localTime(next);
  return [
    context.aloc(
      'Last success: $success|Thành công gần nhất: $success|Последний успешный запуск: $success',
    ),
    context.aloc(
      'Next automatic run: $automatic|Lần tự động tiếp theo: $automatic|Следующий автозапуск: $automatic',
    ),
  ];
}

String _cooldownText(BuildContext context, Duration remaining) {
  final seconds = (remaining.inMicroseconds / Duration.microsecondsPerSecond)
      .ceil();
  String two(int value) => value.toString().padLeft(2, '0');
  final text = [
    if (seconds >= 3600) two(seconds ~/ 3600),
    two(seconds ~/ 60 % 60),
    two(seconds % 60),
  ].join(':');
  return context.aloc(
    'Available in $text|Có thể chạy sau $text|Доступно через $text',
  );
}

/// An optional live view of the server. Keep polling scoped to the screen.
class _SyncMonitor {
  _SyncMonitor(this.fetch, this.interval, this.now, this.onChange);
  final DateTime Function() now;
  final ticks = ValueNotifier<int>(0);
  Timer? _countdown;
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

  Duration? remaining(String task) {
    final left = states[task]?.nextAllowedAt?.difference(now());
    return left != null && left > Duration.zero ? left : null;
  }

  // Only the controls need a repaint each second. Notify the whole toolbar
  // when a limit expires so even its layout metadata becomes enabled again.
  void _scheduleTick() {
    _countdown?.cancel();
    final start = now();
    final deadlines = states.values
        .map((state) => state.nextAllowedAt)
        .whereType<DateTime>()
        .where((end) => end.isAfter(start));
    if (deadlines.isEmpty) return;
    final first = deadlines.reduce((a, b) => a.isBefore(b) ? a : b);
    final left = first.difference(start);
    const second = Duration(seconds: 1);
    _countdown = Timer(left < second ? left : second, () {
      if (!now().isBefore(first)) onChange({});
      if (_disposed) return;
      ticks.value++;
      _scheduleTick();
    });
  }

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
      if (notify) {
        _scheduleTick();
        onChange(changed);
      }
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
    _countdown?.cancel();
    ticks.dispose();
    _timer?.cancel();
  }
}
