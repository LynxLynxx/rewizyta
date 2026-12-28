import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/contacts_import/widgets/contacts_import_button.dart';
import 'package:rewizyta/pages/contacts_import/widgets/contacts_import_list.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The title and hint over the list, the main button under it.
class const ContactsImportBody({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    final hasNoRows = context.select<ContactsImportCubit, bool>(
      (cubit) => cubit.state.rows.isEmpty,
    );
    // At most 92% of the screen, the sheet's drag handle included.
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92 - kMinInteractiveDimension;
    final header = [
      Row(
        children: [
          Expanded(child: Text(l10n.contactsImportTitle, style: textTheme.titleLarge)),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              l10n.cancel,
              style: const TextStyle(decoration: TextDecoration.underline),
            ),
          ),
        ],
      ),
      Text(
        l10n.contactsImportHint,
        style: textTheme.bodyMedium?.copyWith(color: context.appColors.text2),
      ),
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              // Without rows the header scrolls with the message: under large
              // text on a small phone it alone is taller than the sheet.
              if (hasNoRows)
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [
                        ...header,
                        const ContactsImportList(),
                      ],
                    ),
                  ),
                )
              else ...[
                ...header,
                const Flexible(child: ContactsImportList()),
              ],
              const ContactsImportButton(),
            ],
          ),
        ),
      ),
    );
  }
}
