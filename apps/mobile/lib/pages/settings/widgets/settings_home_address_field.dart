import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The address typed to become the home. It reads its value once; the
/// cubit's home field version re-keys it when a lookup empties it.
class const SettingsHomeAddressField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (version, error) = context.select<SettingsCubit, (int, ProfileValidationError?)>(
      (cubit) => (
        cubit.state.homeFieldVersion,
        switch (cubit.state.error) {
          final error?
              when error == ProfileValidationError.homeNotFound ||
                  error == ProfileValidationError.homePending =>
            error,
          _ => null,
        },
      ),
    );
    return _AddressField(
      key: ValueKey(version),
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialAddress: context.read<SettingsCubit>().state.homeAddress,
      error: error,
      onChanged: (value) => context.read<SettingsCubit>().update(homeAddress: value),
      onSubmitted: () => context.read<SettingsCubit>().locateHome(),
    );
  }
}

class const _AddressField({
  super.key,
  required final String initialAddress,
  required final ProfileValidationError? error,
  required final ValueChanged<String> onChanged,
  required final VoidCallback onSubmitted,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LimitedField(
      label: l10n.settingsHome,
      limit: TextLimits.address,
      initialValue: initialAddress,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: onChanged,
        onFieldSubmitted: (_) => onSubmitted(),
        autofillHints: const [AutofillHints.fullStreetAddress],
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: l10n.settingsHomeHint,
          errorText: error?.localizedMessage(context),
        ),
      ),
    );
  }
}
