import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/theme/app_colors.dart';
import 'package:rewizyta/app/theme/app_theme.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/router/routes/routing/due_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Dziś: the start screen, the selected day's stops in route order.
class const TodayPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<TodayCubit>()..init(),
      child: const TodayView(),
    );
  }
}

@visibleForTesting
class const TodayView({super.key}) extends StatefulWidget {
  @override
  State<TodayView> createState() => _TodayViewState();
}

class _TodayViewState()
    extends State<TodayView>
    with ErrorHandlerStateMixin<TodayCubit, TodayView> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<TodayCubit, TodayState>(
      builder: (context, state) {
        final stops = state.days.elementAtOrNull(state.selected)?.stops ?? const [];
        return Scaffold(
          appBar: AppBar(title: Text(l10n.todayTitle)),
          body: state.isLoading
              ? const Center(child: CircularProgressIndicator())
              : stops.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l10n.todayEmpty, style: context.textTheme.bodyLarge),
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton(
                          onPressed: () => const DueRoute().go(context),
                          child: Text(l10n.todayOpenDue),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  children: [for (final stop in stops) ListTile(title: Text(stop.name))],
                ),
        );
      },
    );
  }
}
