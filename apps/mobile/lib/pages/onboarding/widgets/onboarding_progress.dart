import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A bar per step, the reached ones in the accent colour, and `onboardingStep`.
class const OnboardingProgress({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (step, total, isLoading) = context.select<OnboardingCubit, (int, int, bool)>((cubit) {
      final OnboardingState(:steps, :step, :isLoading) = cubit.state;
      return (steps.indexOf(step) + 1, steps.length, isLoading);
    });
    // How many steps there are is known only once loaded; the space is kept.
    return Visibility(
      visible: !isLoading,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: _Progress(step: step, total: total),
    );
  }
}

class const _Progress({required final int step, required final int total}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 12, AppSpacing.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          // Read out by the label below.
          Row(
            spacing: 6,
            children: [
              for (var bar = 1; bar <= total; bar++)
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: bar <= step
                          ? context.appColors.accent
                          : context.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
          Text(
            context.l10n.onboardingStep(step, total),
            style: context.textTheme.bodySmall?.copyWith(
              fontFamily: AppFonts.mono,
              fontSize: 13,
              color: context.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
