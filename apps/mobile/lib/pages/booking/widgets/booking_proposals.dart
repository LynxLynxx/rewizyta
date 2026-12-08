import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Proponowane": the suggested days, nothing when there are none.
class const BookingProposals({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final count = context.select<BookingCubit, int>((cubit) => cubit.state.proposals.length);
    if (count == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(text: context.l10n.bookingProposals, color: context.appColors.accentText),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [for (var index = 0; index < count; index++) _ProposalChip(index: index)],
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

class const _ProposalChip({required final int index}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final proposal = context.select<BookingCubit, BookingProposalViewModel?>(
      (cubit) => cubit.state.proposals.elementAtOrNull(index),
    );
    if (proposal == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return ActionChip(
      // The whole weekday for screen readers, not "śr".
      label: Text(proposal.label(l10n), semanticsLabel: proposal.spokenLabel(l10n)),
      onPressed: () => context.read<BookingCubit>().selectDate(proposal.date),
    );
  }
}
