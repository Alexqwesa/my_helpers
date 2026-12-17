import 'package:flutter/gestures.dart';
import 'package:my_helpers_flutter/material_compat.dart';

class DirectionalTooltip extends StatefulWidget {
  final String? message;
  final InlineSpan? richMessage;
  final Widget child;

  /// Optional minimum height. Defaults to the ambient tooltip theme.
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double verticalOffset;

  /// Retained for compatibility. Pointer movement determines placement.
  final bool preferBelow;
  final bool excludeFromSemantics;
  final Decoration? decoration;
  final TextStyle? textStyle;
  final Duration? waitDuration;
  final Duration? showDuration;
  final TooltipTriggerMode triggerMode;
  final bool? enableFeedback;

  const DirectionalTooltip({
    super.key,
    this.message,
    this.richMessage,
    required this.child,
    this.height,
    this.padding,
    this.margin,
    this.verticalOffset = 24.0,
    this.preferBelow = true,
    this.excludeFromSemantics = false,
    this.decoration,
    this.textStyle,
    this.waitDuration,
    this.showDuration,
    this.triggerMode = TooltipTriggerMode.longPress,
    this.enableFeedback,
  }) : assert(message != null || richMessage != null);

  @override
  State<DirectionalTooltip> createState() => _TooltipState();
}

class _TooltipState extends State<DirectionalTooltip> {
  Offset? _lastHoverPosition;
  bool _movingDown = false;

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    return MouseRegion(
      onHover: (PointerHoverEvent event) {
        final currentPos = event.position;
        if (_lastHoverPosition != null) {
          final dy = currentPos.dy - _lastHoverPosition!.dy;
          if (dy != 0) {
            setState(() {
              _movingDown = dy > 0;
            });
          }
        }
        _lastHoverPosition = currentPos;
      },
      child: Tooltip(
        message: widget.message,
        richMessage: widget.richMessage,
        constraints: height == null ? null : BoxConstraints(minHeight: height),
        padding: widget.padding,
        margin: widget.margin,
        verticalOffset: widget.verticalOffset,
        // Dynamic behavior: if the mouse is moving down, show the tooltip above.
        preferBelow: !_movingDown,
        excludeFromSemantics: widget.excludeFromSemantics,
        decoration: widget.decoration,
        textStyle: widget.textStyle,
        waitDuration: widget.waitDuration,
        showDuration: widget.showDuration,
        triggerMode: widget.triggerMode,
        enableFeedback: widget.enableFeedback,
        child: widget.child,
      ),
    );
  }
}
