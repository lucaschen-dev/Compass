import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class SwipeReply extends StatefulWidget {
  const SwipeReply({
    super.key,
    required this.onActions,
    required this.onReply,
    required this.child,
  });

  final VoidCallback? onActions;
  final VoidCallback? onReply;
  final Widget child;

  @override
  State<SwipeReply> createState() => _SwipeReplyState();
}

class _SwipeReplyState extends State<SwipeReply>
    with SingleTickerProviderStateMixin {
  static const _threshold = 44.0;
  static const _maxDistance = 62.0;
  static const _replyAction = CustomSemanticsAction(label: 'Reply');
  static const _menuAction = CustomSemanticsAction(label: 'Message actions');

  late final _slide = AnimationController.unbounded(vsync: this);
  bool _showFocus = false;

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails details) {
    final previous = _slide.value;
    _slide.value = (previous + details.delta.dx).clamp(0.0, _maxDistance);
    if (previous < _threshold && _slide.value >= _threshold) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  void _reset() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _slide.value = 0;
    } else {
      unawaited(
        _slide.animateTo(
          0,
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _release(DragEndDetails _) {
    final shouldReply = _slide.value >= _threshold;
    _reset();
    if (shouldReply) widget.onReply?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final onReply = widget.onReply;
    final onActions = widget.onActions;
    final swipe = Semantics(
      customSemanticsActions: {_replyAction: ?onReply, _menuAction: ?onActions},
      child: GestureDetector(
        onLongPress: widget.onActions,
        onSecondaryTap: widget.onActions,
        onHorizontalDragStart: onReply == null ? null : (_) => _slide.stop(),
        onHorizontalDragUpdate: onReply == null ? null : _drag,
        onHorizontalDragEnd: onReply == null ? null : _release,
        onHorizontalDragCancel: onReply == null ? null : _reset,
        child: AnimatedBuilder(
          animation: _slide,
          child: widget.child,
          builder: (context, child) {
            final distance = _slide.value;
            final replyIcon = IgnorePointer(
              child: ExcludeSemantics(
                child: Opacity(
                  opacity: (distance / _threshold).clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: distance >= _threshold
                          ? colors.primary
                          : colors.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 30,
                      child: Icon(
                        Icons.reply_rounded,
                        color: distance >= _threshold
                            ? colors.onPrimary
                            : colors.onPrimaryContainer,
                        size: 17,
                      ),
                    ),
                  ),
                ),
              ),
            );
            return Stack(
              clipBehavior: Clip.none,
              children: [
                if (!reduceMotion)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: replyIcon,
                    ),
                  ),
                Transform.translate(
                  offset: Offset(reduceMotion ? 0 : distance, 0),
                  child: child,
                ),
                if (reduceMotion)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: replyIcon,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
    if (onActions == null) return swipe;
    return FocusableActionDetector(
      onShowFocusHighlight: (show) => setState(() => _showFocus = show),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.contextMenu): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.f10, shift: true): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onActions();
            return null;
          },
        ),
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: _showFocus ? Border.all(color: colors.primary) : null,
        ),
        child: swipe,
      ),
    );
  }
}
