import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/restore/widgets/restore_action.dart';
import 'package:rewizyta/pages/restore/widgets/restore_message.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The restore screen (`/restore`): the gate's stop between Logowanie and the
/// app while the signed-in account's data comes back from the server. The
/// only screen that waits on the network. Leaving it is the gate's job: the
/// first pull committing sends the router to the Today tab or the first-run
/// screen, a sign-out to sign-in.
class const RestorePage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<RestoreCubit>()..init(),
      child: const RestoreView(),
    );
  }
}

@visibleForTesting
class const RestoreView({super.key}) extends StatefulWidget {
  @override
  State<RestoreView> createState() => _RestoreViewState();
}

class _RestoreViewState() extends State<RestoreView> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The user may leave the app while it restores; coming back retries a
    // failed run at once instead of waiting out the backoff.
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(context.read<RestoreCubit>().retry()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.appTitle, style: context.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.lg),
              const RestoreMessage(),
              const SizedBox(height: AppSpacing.lg),
              const RestoreAction(),
              const SizedBox(height: AppSpacing.md),
              // Never a skip: the way out of a wrong account or a server
              // that keeps refusing, and it loses nothing.
              TextButton(
                onPressed: () => unawaited(context.read<RestoreCubit>().signOut()),
                child: Text(l10n.restoreSignOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
