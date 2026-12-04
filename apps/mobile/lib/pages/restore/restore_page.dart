import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/theme/app_colors.dart';
import 'package:rewizyta/app/theme/app_theme.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The restore screen (`/restore`): the gate's stop between Logowanie and the
/// app while the signed-in account's data comes back from the server. The
/// only screen that waits on the network. Leaving it is the gate's job: the
/// first pull committing sends the router to Dziś, a sign-out to Logowanie.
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
    RestoreCubit cubit() => context.read<RestoreCubit>();
    final state = context.watch<RestoreCubit>().state;
    final (title, lead) = switch (state) {
      RestoreRunning() => (l10n.restoreTitle, l10n.restoreLead),
      RestoreFailed(:final failure) => (
        l10n.restoreFailedTitle,
        failure.localizedMessage(l10n),
      ),
      RestoreOtherAccount(:final unsentCount) => (
        l10n.restoreOtherAccountTitle,
        l10n.restoreOtherAccountLead(unsentCount),
      ),
    };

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
              // Announced when the state changes, the reason and the count
              // with it: a failure, another failure, the question. The
              // heading stays its own node.
              Semantics(
                container: true,
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      // Android marks a heading by its level alone.
                      headingLevel: 1,
                      child: Text(title, style: context.textTheme.headlineSmall),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(lead),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              switch (state) {
                // The heading above already says what runs.
                RestoreRunning() => const Center(child: CircularProgressIndicator()),
                RestoreFailed() => FilledButton(
                  onPressed: () => unawaited(cubit().retry()),
                  child: Text(l10n.restoreRetry),
                ),
                RestoreOtherAccount() => FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.colorScheme.error,
                    foregroundColor: context.colorScheme.onError,
                  ),
                  onPressed: () => unawaited(cubit().wipeOtherAccount()),
                  child: Text(l10n.restoreWipe),
                ),
              },
              const SizedBox(height: AppSpacing.md),
              // Never a skip: the way out of a wrong account or a server
              // that keeps refusing, and it loses nothing.
              TextButton(
                onPressed: () => unawaited(cubit().signOut()),
                child: Text(l10n.restoreSignOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
