import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta/pages/contacts_import/contacts_import_sheet.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_actions.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_pop_scope.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_progress.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_resume_refresh.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_step_body.dart';
import 'package:rewizyta/router/routes/routing/clients_route.dart';
import 'package:rewizyta/router/routes/routing/today_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// First run (`/onboarding`): business details and trades, the promo code, the
/// caller card, the question about analytics, then where the clients come from.
/// Skipping the first step takes all of the trades, asks that question if it is
/// still open and opens the Today tab.
class const OnboardingPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) {
        final cubit = Dependencies.instance.get<OnboardingCubit>();
        unawaited(cubit.init());
        return cubit;
      },
      child: const OnboardingView(),
    );
  }
}

@visibleForTesting
class const OnboardingView({super.key}) extends StatefulWidget {
  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState()
    extends State<OnboardingView>
    with
        ErrorHandlerStateMixin<OnboardingCubit, OnboardingView>,
        SignalHandlerStateMixin<OnboardingCubit, OnboardingSignal, OnboardingView> {
  /// Shows unknown errors too: a failed database write is one, and a question
  /// that stays says nothing by itself.
  @override
  void handleError(Object error) {
    if (error is LocalizedException) handleLocalizedException(error);
  }

  @override
  void handleSignal(OnboardingSignal signal) {
    switch (signal) {
      case OnboardingSignal.finished:
        const TodayRoute().go(context);
    }
  }

  /// `onboardingStart` on the last step: to the import or to the new-client form.
  Future<void> _start() async {
    switch (context.read<OnboardingCubit>().state.source) {
      case OnboardingSource.manual:
        const ClientNewRoute().go(context);
      case OnboardingSource.contacts:
        final added = await ContactsImportSheet.show(context);
        if (added == null || !mounted) return;
        if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
        // Read before leaving: this view goes away with the route.
        final messenger = ScaffoldMessenger.of(context);
        final l10n = context.l10n;
        const ClientsRoute().go(context);
        if (added > 0) messenger.showWriteConfirmation(l10n.contactsImportAdded(added));
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingResumeRefresh(
      child: OnboardingPopScope(
        child: Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const OnboardingProgress(),
                const Expanded(child: OnboardingStepBody()),
                OnboardingActions(onStart: _start),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
