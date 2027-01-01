// The client's own text fields. Each reads its value once, as a TextFormField
// does; ClientFormBody's version key is what resets them.

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class const ClientFormNameField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasError = context.select<ClientFormCubit, bool>(
      (cubit) => cubit.state.error == ClientValidationError.nameEmpty,
    );
    final l10n = context.l10n;
    return LimitedField(
      label: l10n.clientFormName,
      limit: TextLimits.name,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<ClientFormCubit>().state.name,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => context.read<ClientFormCubit>().update(name: value),
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          hintText: l10n.clientFormNameHint,
          errorText: hasError ? ClientValidationError.nameEmpty.localizedMessage(context) : null,
        ),
      ),
    );
  }
}

class const ClientFormPhoneField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasError = context.select<ClientFormCubit, bool>(
      (cubit) => cubit.state.error == ClientValidationError.phoneInvalid,
    );
    final l10n = context.l10n;
    return LimitedField(
      label: l10n.clientFormPhone,
      limit: TextLimits.phone,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<ClientFormCubit>().state.phone,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => context.read<ClientFormCubit>().update(phone: value),
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono),
        decoration: InputDecoration(
          hintText: l10n.clientFormPhoneHint,
          errorText: hasError ? ClientValidationError.phoneInvalid.localizedMessage(context) : null,
        ),
      ),
    );
  }
}

class const ClientFormAddressField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LimitedField(
      label: context.l10n.clientFormAddress,
      limit: TextLimits.address,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<ClientFormCubit>().state.addressLine,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => context.read<ClientFormCubit>().update(addressLine: value),
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
      ),
    );
  }
}

class const ClientFormPostalCodeField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LimitedField(
      label: context.l10n.clientFormPostalCode,
      limit: TextLimits.shortValue,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<ClientFormCubit>().state.postalCode,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => context.read<ClientFormCubit>().update(postalCode: value),
        keyboardType: TextInputType.datetime,
        textInputAction: TextInputAction.next,
      ),
    );
  }
}

class const ClientFormTownField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LimitedField(
      label: context.l10n.clientFormTown,
      limit: TextLimits.name,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<ClientFormCubit>().state.town,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => context.read<ClientFormCubit>().update(town: value),
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
      ),
    );
  }
}

class const ClientFormNoteField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LimitedField(
      label: context.l10n.clientNote,
      limit: TextLimits.note,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<ClientFormCubit>().state.note,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => context.read<ClientFormCubit>().update(note: value),
        textCapitalization: TextCapitalization.sentences,
        minLines: 2,
        maxLines: 5,
      ),
    );
  }
}
