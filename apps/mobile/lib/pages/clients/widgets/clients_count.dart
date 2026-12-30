import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// How many clients there are, in the app bar; nothing until they are read.
class const ClientsCount({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (status, count) = context.select<ClientsCubit, (ListStatus, int)>(
      (cubit) => (cubit.state.status, cubit.state.items.length),
    );
    if (status != ListStatus.ready) return const SizedBox.shrink();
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
