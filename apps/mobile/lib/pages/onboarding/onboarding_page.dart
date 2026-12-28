import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_actions.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_profile_fields.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_trade_chips.dart';
import 'package:rewizyta/router/routes/routing/today_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Pierwsze uruchomienie (`/onboarding`): business details and trades, or skip
/// and take all of the trades. Either way Dziś follows.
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
  @override
  void handleSignal(OnboardingSignal signal) {
    switch (signal) {
      case OnboardingSignal.finished:
        const TodayRoute().go(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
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
                    Semantics(
                      header: true,
                      // Android marks a heading by its level alone.
                      headingLevel: 1,
                      child: Text(l10n.onboardingTitle, style: context.textTheme.headlineMedium),
                    ),
                    const OnboardingProfileFields(),
                    FieldLabel(label: l10n.onboardingTrades),
                    const OnboardingTradeChips(),
                  ],
                ),
              ),
            ),
            const OnboardingActions(),
          ],
        ),
      ),
    );
  }
}
