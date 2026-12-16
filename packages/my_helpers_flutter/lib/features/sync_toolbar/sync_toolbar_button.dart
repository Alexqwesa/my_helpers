part of 'sync_toolbar.dart';

/// Return an optional public summary. Throw if the operation fails.
typedef SyncOperation = Future<String?> Function();

/// Presentation shared between the toolbar and its overflow menu.
/// Text accepts either a plain string or an en|vi|ru translation.
class SyncToolbarButton {
  const SyncToolbarButton({
    required this.task,
    required this.icon,
    required this.tooltip,
    this.menuLabel,
    this.workingMessage,
    this.successMessage,
    this.hidePriority = 100,
    this.toolbarWidth = 48,
  });

  final String task;
  final IconData icon;
  final String tooltip;
  final String? menuLabel;
  final String? workingMessage;
  final String? successMessage;
  final int hidePriority;
  final double toolbarWidth;

  /// Keep the task key so a presentation change preserves the current result.
  /// Empty working or success text silences that default notification.
  SyncToolbarButton copyWith({
    IconData? icon,
    String? tooltip,
    String? menuLabel,
    String? workingMessage,
    String? successMessage,
    int? hidePriority,
    double? toolbarWidth,
  }) => SyncToolbarButton(
    task: task,
    icon: icon ?? this.icon,
    tooltip: tooltip ?? this.tooltip,
    menuLabel: menuLabel ?? this.menuLabel,
    workingMessage: workingMessage ?? this.workingMessage,
    successMessage: successMessage ?? this.successMessage,
    hidePriority: hidePriority ?? this.hidePriority,
    toolbarWidth: toolbarWidth ?? this.toolbarWidth,
  );
}
