import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'compass_backdrop.dart';
import 'compass_policy_links.dart';

class CompassWelcome extends StatefulWidget {
  const CompassWelcome({
    super.key,
    required this.onFindSchool,
    this.onAdminLogin,
    this.onActivateDemo,
    this.deletionStatus,
  });

  final VoidCallback onFindSchool;
  final VoidCallback? onAdminLogin;
  final VoidCallback? onActivateDemo;
  final Widget? deletionStatus;

  @override
  State<CompassWelcome> createState() => _CompassWelcomeState();
}

class _CompassWelcomeState extends State<CompassWelcome> {
  Timer? _hold;
  int? _heldPointer;
  Offset? _heldPosition;

  void _cancelHold() {
    _hold?.cancel();
    _hold = null;
    _heldPointer = null;
    _heldPosition = null;
  }

  @override
  void dispose() {
    _cancelHold();
    super.dispose();
  }

  Widget _wordmark() {
    const mark = CompassWordmark(size: 26);
    if (widget.onActivateDemo == null) return mark;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (_heldPointer != null) {
          _cancelHold();
          return;
        }
        if (event.buttons != 1) return;
        _heldPointer = event.pointer;
        _heldPosition = event.position;
        _hold = Timer(const Duration(seconds: 10), () {
          _cancelHold();
          if (mounted) widget.onActivateDemo?.call();
        });
      },
      onPointerMove: (event) {
        if (event.pointer == _heldPointer &&
            (event.position - _heldPosition!).distance > 18) {
          _cancelHold();
        }
      },
      onPointerUp: (event) {
        if (event.pointer == _heldPointer) _cancelHold();
      },
      onPointerCancel: (event) {
        if (event.pointer == _heldPointer) _cancelHold();
      },
      child: mark,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: CompassBackdrop(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) => CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    (viewport.maxHeight * .10).clamp(30, 86),
                    24,
                    24,
                  ),
                  child: Column(
                    children: [
                      Center(child: _wordmark()),
                      const SizedBox(height: 24),
                      const Spacer(),
                      SizedBox(
                        width: 320,
                        child: FilledButton(
                          onPressed: widget.onFindSchool,
                          child: const Text('Find Your School'),
                        ),
                      ),
                      if (widget.onAdminLogin case final onAdminLogin?) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: onAdminLogin,
                          child: const Text('Admin Login'),
                        ),
                      ],
                      const Spacer(),
                      ?widget.deletionStatus,
                      const CompassPolicyLinks(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
