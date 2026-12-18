part of 'sync_toolbar.dart';

/// Keep the context menu reachable even when the primary action is disabled.
class _SyncActionMenu extends StatelessWidget {
  const _SyncActionMenu({
    required this.task,
    required this.child,
    required this.updates,
    required this.canRun,
    required this.onRun,
    required this.onSchedule,
    required this.onInfo,
    required this.editable,
  });

  final String task;
  final Widget child;
  final Listenable updates;
  final bool Function() canRun;
  final VoidCallback onRun;
  final VoidCallback onSchedule;
  final VoidCallback onInfo;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MenuAnchor(
      consumeOutsideTap: true,
      menuChildren: [
        ListenableBuilder(
          listenable: updates,
          builder: (context, _) => MenuItemButton(
            key: ValueKey('sync-run-$task'),
            leadingIcon: const Icon(Icons.play_arrow_outlined),
            onPressed: canRun() ? onRun : null,
            child: Text(context.aloc('Run now|Chạy ngay|Запустить сейчас')),
          ),
        ),
        MenuItemButton(
          key: ValueKey('sync-schedule-$task'),
          leadingIcon: const Icon(Icons.schedule_outlined),
          onPressed: onSchedule,
          child: Text(
            editable
                ? context.aloc('Edit schedule|Chỉnh lịch|Настроить расписание')
                : context.aloc('Schedule|Lịch chạy|Расписание'),
          ),
        ),
        MenuItemButton(
          key: ValueKey('sync-info-$task'),
          leadingIcon: const Icon(Icons.info_outline),
          onPressed: onInfo,
          child: Text(context.aloc('Info|Thông tin|Информация')),
        ),
      ],
      child: child,
      builder: (context, menu, child) {
        void open([Offset? position]) {
          Tooltip.dismissAllToolTips();
          menu.open(position: position);
        }

        final target = CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.contextMenu): open,
            const SingleActivator(LogicalKeyboardKey.f10, shift: true): open,
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: (details) => open(details.localPosition),
            onSecondaryTapUp: (details) => open(details.localPosition),
            child: TooltipTheme(
              // Mouse hover still shows the tooltip. Long press opens the menu.
              data: TooltipTheme.of(context).copyWith(
                triggerMode: TooltipTriggerMode.manual,
                textAlign: TextAlign.start,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                textStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
                  height: 1.5,
                  color: colors.onInverseSurface,
                ),
                decoration: BoxDecoration(
                  color: colors.inverseSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: child!,
            ),
          ),
        );
        return kIsWeb ? _BrowserMenuRegion(child: target) : target;
      },
    );
  }
}

// Flutter Web otherwise shows the browser menu over the action menu. Limit
// suppression to these targets and preserve an app's existing policy.
class _BrowserMenuRegion extends StatefulWidget {
  const _BrowserMenuRegion({required this.child});
  final Widget child;

  @override
  State<_BrowserMenuRegion> createState() => _BrowserMenuRegionState();
}

class _BrowserMenuRegionState extends State<_BrowserMenuRegion> {
  static int _hovered = 0;
  static bool _restore = false;
  bool _inside = false;

  void _hover(bool inside) {
    if (_inside == inside) return;
    _inside = inside;
    if (inside) {
      if (_hovered++ == 0) {
        _restore = BrowserContextMenu.enabled;
        if (_restore) unawaited(BrowserContextMenu.disableContextMenu());
      }
    } else if (--_hovered == 0 && _restore) {
      unawaited(BrowserContextMenu.enableContextMenu());
    }
  }

  @override
  void dispose() {
    _hover(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _hover(true),
    onExit: (_) => _hover(false),
    child: widget.child,
  );
}

extension _SyncDialogs on SyncToolbarController {
  Future<void> _showDetails(
    BuildContext context, {
    required String task,
    required String label,
    required String description,
    required IconData icon,
    required SyncScheduleEditor? schedule,
    required bool scheduleOnly,
  }) async {
    final monitor = _monitor;
    if (scheduleOnly && schedule != null) {
      final saved = await schedule.edit(context);
      if (saved && !_disposed) await refreshState();
      return;
    }
    final interval = schedule is SyncSchedule ? schedule : null;
    final hours = interval?._readHours();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: ValueKey('sync-details-$task'),
        scrollable: true,
        title: Row(
          children: [
            Icon(scheduleOnly ? Icons.schedule : icon),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: SelectionArea(
            child: ListenableBuilder(
              listenable: Listenable.merge([this, monitor?.ticks]),
              builder: (context, _) {
                final theme = Theme.of(context);
                final state = monitor?.states[task];
                final local = _results[task];
                final running = _running == task || state?.status == 'running';
                final failed =
                    !running &&
                    (local == null ? state?.status == 'error' : !local.ok);
                final remaining = monitor?.remaining(task);
                final ready =
                    monitor != null && !monitor.loading && !monitor.unavailable;
                final status = running
                    ? context.aloc('Running|Đang chạy|Выполняется')
                    : failed
                    ? context.aloc(
                        'Last result: error|Kết quả gần nhất: lỗi|Последний результат: ошибка',
                      )
                    : local?.ok == true || state?.status == 'success'
                    ? context.aloc(
                        'Last result: success|Kết quả gần nhất: thành công|Последний результат: успешно',
                      )
                    : context.aloc(
                        'No recent run|Chưa có lần chạy|Нет данных о запусках',
                      );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (description != label) Text(description),
                    if (monitor?.unavailable ?? false)
                      Text(_unavailableText(context))
                    else if (monitor?.loading ?? false)
                      const LinearProgressIndicator()
                    else ...[
                      if (!scheduleOnly) ...[
                        const SizedBox(height: 8),
                        Text(
                          status,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: failed
                                ? theme.colorScheme.error
                                : theme.colorScheme.primary,
                          ),
                        ),
                        if (failed && local?.detail != null)
                          Text(local!.detail!),
                        if (!running && _busy) buildActivity(context),
                        if (state?.startedAt != null) ...[
                          const SizedBox(height: 6),
                          Text(_taskTime(context, state!)),
                          if (state.finishedAt case final end?)
                            Text(
                              context.aloc(
                                'Finished: ${_localTime(end)}|Kết thúc: ${_localTime(end)}|Завершено: ${_localTime(end)}',
                              ),
                            ),
                        ],
                      ],
                      if (ready) ...[
                        const Divider(height: 24),
                        for (final line in _timingLines(context, state))
                          Text(line),
                        if (remaining != null)
                          Text(_cooldownText(context, remaining)),
                        if (state?.nextAllowedAt case final allowed?
                            when remaining != null)
                          Text(
                            context.aloc(
                              'Available at: ${_localTime(allowed)}|Có thể chạy lúc: ${_localTime(allowed)}|Доступно с: ${_localTime(allowed)}',
                            ),
                          ),
                      ],
                      if (scheduleOnly)
                        Text(
                          context.aloc(
                            state?.nextScheduledAt == null
                                ? 'Manual runs only|Chỉ chạy thủ công|Только ручной запуск'
                                : 'Managed by the server|Do máy chủ quản lý|Расписание задаётся сервером',
                          ),
                        ),
                    ],
                    if (hours != null)
                      FutureBuilder<int?>(
                        future: hours,
                        builder: (context, snapshot) =>
                            snapshot.connectionState != ConnectionState.done
                            ? const LinearProgressIndicator()
                            : Text(
                                snapshot.data == null
                                    ? context.aloc(
                                        'Interval unavailable|Không tải được chu kỳ|Интервал недоступен',
                                      )
                                    : interval!._summary(
                                        context,
                                        snapshot.data!,
                                      ),
                              ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        actions: [
          if (monitor != null)
            TextButton.icon(
              icon: const Icon(Icons.refresh),
              onPressed: refreshState,
              label: Text(context.aloc('Refresh|Làm mới|Обновить')),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.aloc('Close|Đóng|Закрыть')),
          ),
        ],
      ),
    );
  }
}
