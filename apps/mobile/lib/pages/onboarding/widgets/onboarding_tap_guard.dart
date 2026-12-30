import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

/// Swallows taps on [child] for a moment after [step] changes: the next step's
/// buttons sit where the last one's did, so a double tap would press them.
class const OnboardingTapGuard({
  super.key,
  required final OnboardingStep step,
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
    if (oldWidget.step == widget.step) return;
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
