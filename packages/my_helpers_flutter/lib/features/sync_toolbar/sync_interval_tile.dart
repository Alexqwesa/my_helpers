part of 'sync_toolbar.dart';

const _hrIntervalTitle =
    'Automatic HR user sync|Tự động đồng bộ người dùng HR|Автосинхронизация пользователей HR';
const _hrIntervalDescription =
    'Choose 4 hours to 1 week. Each manual sync can run once every 5 minutes.|'
    'Chọn từ 4 giờ đến 1 tuần. Mỗi thao tác đồng bộ thủ công chỉ được thực hiện một lần trong 5 phút.|'
    'Выберите интервал от 4 часов до 1 недели. Каждую синхронизацию можно запускать вручную раз в 5 минут.';

/// Bind an editable interval to one toolbar action. Reads happen on demand.
class SyncSchedule {
  const SyncSchedule({
    required this.label,
    required this.loadHours,
    required this.saveHours,
    this.description,
    this.minHours = 4,
    this.maxHours = 168,
  }) : assert(minHours > 0 && maxHours >= minHours);

  const SyncSchedule.hrUsers({
    required Future<int> Function() getUserSyncIntervalHours,
    required Future<int> Function(int) setUserSyncIntervalHours,
    String description = _hrIntervalDescription,
  }) : this(
         label: _hrIntervalTitle,
         description: description,
         loadHours: getUserSyncIntervalHours,
         saveHours: setUserSyncIntervalHours,
       );

  final String label;
  final String? description;
  final Future<int> Function() loadHours;
  final Future<int> Function(int) saveHours;
  final int minHours;
  final int maxHours;

  Future<int?> _readHours() async {
    try {
      return await loadHours();
    } on Object catch (error, stack) {
      AppDiagnostics.recordException(
        error,
        stack,
        event: 'sync_interval.load_failed',
      );
      return null;
    }
  }

  Future<int?> showEditor(BuildContext context, {int? current}) =>
      showDialog<int>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _IntervalDialog(config: this, current: current),
      );
}

String _intervalText(BuildContext context, int hours) => hours == 168
    ? context.aloc('Weekly (168 h)|Hằng tuần (168 giờ)|Еженедельно (168 ч)')
    : context.aloc('Every $hours h|Mỗi $hours giờ|Каждые $hours ч');

/// A compact, server-backed interval editor. The server returns the saved
/// hours. Change [key] when changing accounts or switching between schedules.
class SyncIntervalTile extends StatefulWidget {
  const SyncIntervalTile({
    super.key,
    required this.label,
    required this.loadHours,
    required this.saveHours,
    this.onSaved,
    this.description,
    this.minHours = 4,
    this.maxHours = 168,
  }) : assert(minHours > 0 && maxHours >= minHours);

  const SyncIntervalTile.hrUsers({
    Key? key,
    required Future<int> Function() getUserSyncIntervalHours,
    required Future<int> Function(int) setUserSyncIntervalHours,
    VoidCallback? onSaved,
    String description = _hrIntervalDescription,
  }) : this(
         key: key,
         description: description,
         label: _hrIntervalTitle,
         loadHours: getUserSyncIntervalHours,
         saveHours: setUserSyncIntervalHours,
         onSaved: onSaved,
       );

  final String label;
  final String? description;
  final Future<int> Function() loadHours;
  final Future<int> Function(int) saveHours;

  /// Refresh the toolbar's next due time after a successful edit.
  final VoidCallback? onSaved;
  final int minHours;
  final int maxHours;

  @override
  State<SyncIntervalTile> createState() => _SyncIntervalTileState();
}

class _SyncIntervalTileState extends State<SyncIntervalTile> {
  int? _hours;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  SyncSchedule get _schedule => SyncSchedule(
    label: widget.label,
    description: widget.description,
    loadHours: widget.loadHours,
    saveHours: widget.saveHours,
    minHours: widget.minHours,
    maxHours: widget.maxHours,
  );

  Future<void> _load() async {
    final hours = await _schedule._readHours();
    if (!mounted) return;
    setState(() {
      _hours = hours;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    final saved = await _schedule.showEditor(context, current: _hours);
    if (!mounted || saved == null) return;
    setState(() => _hours = saved);
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final label = context.aloc(widget.label);
    final hours = _hours;
    final interval = hours == null ? '' : _intervalText(context, hours);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: InkWell(
        key: const ValueKey('sync-interval-edit'),
        onTap: _loading
            ? null
            : hours != null
            ? _edit
            : () {
                setState(() => _loading = true);
                unawaited(_load());
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              const Icon(Icons.schedule, size: 20),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: Text(label)),
              const SizedBox(width: 8),
              if (_loading)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else ...[
                Expanded(
                  child: Text(
                    hours == null
                        ? context.aloc(
                            'Load failed. Retry|Tải lỗi. Thử lại|Ошибка. Повторить',
                          )
                        : interval,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  hours == null ? Icons.refresh : Icons.edit_outlined,
                  size: 18,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _IntervalDialog extends StatefulWidget {
  const _IntervalDialog({required this.config, required this.current});
  final SyncSchedule config;
  final int? current;

  @override
  State<_IntervalDialog> createState() => _IntervalDialogState();
}

class _IntervalDialogState extends State<_IntervalDialog> {
  late int? _current = widget.current;
  late int? _hours = widget.current;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (_current == null) unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final value = await widget.config._readHours();
    if (!mounted) return;
    setState(() {
      _current = _hours = value;
      _loading = false;
    });
  }

  bool _saving = false;
  bool _failed = false;

  bool get _valid =>
      _hours != null &&
      _hours! >= widget.config.minHours &&
      _hours! <= widget.config.maxHours;

  Future<void> _save() async {
    if (_saving || !_valid || _hours == _current) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final saved = await widget.config.saveHours(_hours!);
      if (mounted) Navigator.of(context).pop(saved);
    } on Object catch (error, stack) {
      AppDiagnostics.recordException(
        error,
        stack,
        event: 'sync_interval.save_failed',
      );
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final range = '${config.minHours}–${config.maxHours}';
    final hint = context.aloc(
      'Whole hours ($range)|Số giờ nguyên ($range)|Целые часы ($range)',
    );
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: Text(context.aloc(config.label)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (config.description case final description?) ...[
              Text(context.aloc(description)),
              const SizedBox(height: 16),
            ],
            if (_loading)
              const LinearProgressIndicator()
            else if (_current == null)
              TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: Text(
                  context.aloc(
                    'Load failed. Retry|Tải lỗi. Thử lại|Ошибка. Повторить',
                  ),
                ),
              )
            else ...[
              if (widget.current == null) ...[
                Text(
                  _intervalText(context, _current!),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                key: const ValueKey('sync-interval-hours'),
                autofocus: true,
                enabled: !_saving,
                initialValue: _current.toString(),
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.aloc(
                    'Interval in hours|Chu kỳ theo giờ|Интервал в часах',
                  ),
                  helperText: hint,
                  errorText: !_valid
                      ? hint
                      : _failed
                      ? context.aloc(
                          'Save failed. Retry|Lưu lỗi. Thử lại|Ошибка сохранения. Повторите',
                        )
                      : null,
                ),
                onChanged: (value) => setState(() {
                  _hours = int.tryParse(value.trim(), radix: 10);
                  _failed = false;
                }),
                onFieldSubmitted: (_) => _save(),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(context.aloc('Cancel|Hủy|Отмена')),
          ),
          FilledButton(
            key: const ValueKey('sync-interval-save'),
            onPressed: _saving || !_valid || _hours == _current ? null : _save,
            child: Text(context.aloc('Save|Lưu|Сохранить')),
          ),
        ],
      ),
    );
  }
}
