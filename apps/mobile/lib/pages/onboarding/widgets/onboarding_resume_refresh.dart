import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

/// Back from the phone's settings, the caller card's access is read again.
class const OnboardingResumeRefresh({super.key, required final Widget child})
    extends StatefulWidget {
  @override
  State<OnboardingResumeRefresh> createState() => _OnboardingResumeRefreshState();
}

class _OnboardingResumeRefreshState() extends State<OnboardingResumeRefresh> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<OnboardingCubit>();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(cubit.refreshCallerCard()));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
