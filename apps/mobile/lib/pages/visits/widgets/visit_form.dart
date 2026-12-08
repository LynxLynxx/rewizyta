import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/visits/widgets/visit_form_buttons.dart';
import 'package:rewizyta/pages/visits/widgets/visit_form_fields.dart';
import 'package:rewizyta/pages/visits/widgets/visit_work_chips.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The loaded visit sheet, scrollable under the keyboard.
class const VisitForm({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.lg, AppSpacing.md, AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(),
          SizedBox(height: AppSpacing.md),
          VisitWorkChips(),
          VisitDateField(),
          VisitPriceField(),
          VisitNoteField(),
          VisitNextDue(),
          SizedBox(height: AppSpacing.md),
          VisitFormButtons(),
        ],
      ),
    );
  }
}

class const _Title() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isEditing = context.select<VisitFormCubit, bool>((cubit) => cubit.state.isEditing);
    return Text(
      isEditing ? context.l10n.visitEdit : context.l10n.visitRecord,
      style: context.textTheme.headlineSmall,
    );
  }
}
