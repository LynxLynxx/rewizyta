import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// How many clients there are, in the app bar; nothing while loading.
class const ClientsCount({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isLoading, count) = context.select<ClientsCubit, (bool, int)>(
      (cubit) => (cubit.state.isLoading, cubit.state.items.length),
    );
    if (isLoading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.md),
      child: Text(
        '$count',
        style: context.textTheme.labelMedium?.copyWith(
          fontFamily: AppFonts.mono,
          color: context.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
