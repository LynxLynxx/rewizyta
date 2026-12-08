import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

class const SignInSubmitButton({super.key, required final String label}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (canSubmit, isBusy) = context.select<SignInCubit, (bool, bool)>(
      (cubit) => (cubit.state.canSubmit, cubit.state.isBusy),
    );
    return FilledButton(
      onPressed: canSubmit ? () => context.read<SignInCubit>().submit() : null,
      // Any call, a resent code too, shows here and is read aloud; the button
      // keeps its place, so screen-reader focus stays on it.
      child: isBusy
          ? Semantics(
              liveRegion: true,
              label: context.l10n.signInBusy,
              child: const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Text(label),
    );
  }
}
