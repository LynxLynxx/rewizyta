import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/contacts_import/widgets/contacts_import_button.dart';
import 'package:rewizyta/pages/contacts_import/widgets/contacts_import_list.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The title and hint over the list, the main button under it.
class const ContactsImportBody({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    // At most 92% of the screen, the sheet's drag handle included.
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92 - kMinInteractiveDimension;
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
              const Flexible(child: ContactsImportList()),
              const ContactsImportButton(),
            ],
          ),
        ),
      ),
    );
  }
}
