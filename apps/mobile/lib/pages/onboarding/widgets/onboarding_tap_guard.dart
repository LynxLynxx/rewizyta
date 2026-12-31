import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Swallows taps on [child] for a moment after [buttons] changes: the new
/// buttons sit where the old ones did, so a tap meant for those would press them.
class const OnboardingTapGuard({
  super.key,
  required final Object buttons,
  required final Widget child,
}) extends StatefulWidget {
  @override
  State<OnboardingTapGuard> createState() => _OnboardingTapGuardState();
}

class _OnboardingTapGuardState() extends State<OnboardingTapGuard> {
  Timer? _timer;
  bool _absorbing = false;

  @override
  void didUpdateWidget(OnboardingTapGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.buttons == widget.buttons) return;
    // A build follows in this frame, so no setState.
    _absorbing = true;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 300), () => setState(() => _absorbing = false));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AbsorbPointer(absorbing: _absorbing, child: widget.child);
}
