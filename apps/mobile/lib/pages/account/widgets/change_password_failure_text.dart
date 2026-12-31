import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Why the change failed, above the buttons and read aloud: a snackbar would be
/// hidden behind the sheet. A refused password stands under its field.
class const ChangePasswordFailureText({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final failure = context.select<ChangePasswordCubit, LocalizedException?>(
      (cubit) => cubit.state.isWrongPassword ? null : cubit.state.failure,
    );
    if (failure == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Semantics(
        liveRegion: true,
        child: Text(
          failure.message(context),
          style: context.textTheme.bodyMedium?.copyWith(color: context.colorScheme.error),
        ),
      ),
    );
  }
}
