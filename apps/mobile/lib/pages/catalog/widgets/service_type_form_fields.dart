import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class const ServiceTypeFormTitle({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isEditing = context.select<ServiceTypeFormCubit, bool>((cubit) => cubit.state.isEditing);
    return Text(
      isEditing ? context.l10n.catalogEditServiceType : context.l10n.catalogNewServiceType,
      style: context.textTheme.headlineSmall,
    );
  }
}

class const ServiceTypeNameField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final template = context.select<ServiceTypeFormCubit, ServiceTypeTemplate?>(
      (cubit) => cubit.state.template,
    );
    return LabeledField(
      label: l10n.catalogName,
      child: TextFormField(
        // Taken once by the field (CLAUDE.md, "Rebuild scope").
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<ServiceTypeFormCubit>().state.name,
        onChanged: (value) => context.read<ServiceTypeFormCubit>().update(name: value),
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          hintText: template?.localizedName(l10n) ?? l10n.catalogNewServiceTypeHint,
        ),
      ),
    );
  }
}

class const ServiceTypeCycleField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isInvalid = context.select<ServiceTypeFormCubit, bool>(
      (cubit) => cubit.state.isCycleInvalid,
    );
    return LabeledField(
      label: l10n.catalogCycleLabel,
      child: TextFormField(
        // Taken once by the field (CLAUDE.md, "Rebuild scope").
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<ServiceTypeFormCubit>().state.cycle,
        onChanged: (value) => context.read<ServiceTypeFormCubit>().update(cycle: value),
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono),
        decoration: InputDecoration(
          helperText: l10n.catalogCycleHelper,
          helperMaxLines: 2,
          errorText: isInvalid ? l10n.catalogCycleInvalid(ServiceType.maxCycleMonths) : null,
        ),
      ),
    );
  }
}

class const ServiceTypePriceField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isInvalid = context.select<ServiceTypeFormCubit, bool>(
      (cubit) => cubit.state.isPriceInvalid,
    );
    return LabeledField(
      label: l10n.catalogPrice,
      child: TextFormField(
        // Taken once by the field (CLAUDE.md, "Rebuild scope").
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<ServiceTypeFormCubit>().state.price,
        onChanged: (value) => context.read<ServiceTypeFormCubit>().update(price: value),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono),
        decoration: InputDecoration(
          hintText: l10n.visitPriceHint,
          errorText: isInvalid ? l10n.visitPriceInvalid : null,
        ),
      ),
    );
  }
}

/// Only an existing type can be archived.
class const ServiceTypeArchiveSwitch({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isEditing, isArchived) = context.select<ServiceTypeFormCubit, (bool, bool)>(
      (cubit) => (cubit.state.isEditing, cubit.state.isArchived),
    );
    if (!isEditing) return const SizedBox.shrink();
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(context.l10n.catalogArchive),
      subtitle: Text(context.l10n.catalogArchiveHint),
      value: isArchived,
      onChanged: (value) => context.read<ServiceTypeFormCubit>().update(isArchived: value),
    );
  }
}

class const ServiceTypeSaveButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final canSave = context.select<ServiceTypeFormCubit, bool>((cubit) => cubit.state.canSave);
    return FilledButton(
      onPressed: canSave ? () => context.read<ServiceTypeFormCubit>().save() : null,
      child: Text(context.l10n.catalogSave),
    );
  }
}
