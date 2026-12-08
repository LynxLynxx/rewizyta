import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class const VisitDateField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = context.select<VisitFormCubit, LastVisitError?>((cubit) => cubit.state.dateError);
    return LabeledField(
      label: l10n.visitDate,
      child: TextFormField(
        // Taken once by the field (CLAUDE.md, "Rebuild scope").
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<VisitFormCubit>().state.date,
        onChanged: (value) => context.read<VisitFormCubit>().update(date: value),
        keyboardType: TextInputType.datetime,
        textInputAction: TextInputAction.next,
        style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono),
        decoration: InputDecoration(
          hintText: l10n.clientFormLastVisitHint,
          errorText: error?.localizedMessage(l10n),
        ),
      ),
    );
  }
}

class const VisitPriceField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isInvalid = context.select<VisitFormCubit, bool>((cubit) => cubit.state.isPriceInvalid);
    return LabeledField(
      label: l10n.visitPrice,
      child: TextFormField(
        // Taken once by the field (CLAUDE.md, "Rebuild scope").
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<VisitFormCubit>().state.price,
        onChanged: (value) => context.read<VisitFormCubit>().update(price: value),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono),
        decoration: InputDecoration(
          hintText: l10n.visitPriceHint,
          errorText: isInvalid ? l10n.visitPriceInvalid : null,
        ),
      ),
    );
  }
}

class const VisitNoteField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LabeledField(
      label: context.l10n.clientNote,
      child: TextFormField(
        // Taken once by the field (CLAUDE.md, "Rebuild scope").
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<VisitFormCubit>().state.note,
        onChanged: (value) => context.read<VisitFormCubit>().update(note: value),
        textCapitalization: TextCapitalization.sentences,
        maxLines: null,
      ),
    );
  }
}

/// When the ticked work makes the client due next; nothing until it is known.
class const VisitNextDue({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final date = context.select<VisitFormCubit, String?>((cubit) => cubit.state.nextDueLabel);
    if (date == null) return const SizedBox.shrink();
    return MergeSemantics(
      child: NextDueBox(
        child: LabelValueRow(
          label: context.l10n.clientFormNextDue,
          value: date,
          style: context.textTheme.bodyMedium?.copyWith(color: context.appColors.soonForeground),
          valueWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
