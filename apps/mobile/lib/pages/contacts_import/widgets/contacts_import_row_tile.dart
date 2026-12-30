import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One contact: the whole row ticks it, unless it is in the book already.
class const ContactsImportRowTile({
  super.key,
  required final ContactsImportRowViewModel row,
  required final bool isFirst,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isTicked = context.select<ContactsImportCubit, bool>(
      (cubit) => cubit.state.selected.contains(row.phone),
    );
    return _ContactsImportRowTile(
      row: row,
      isFirst: isFirst,
      isTicked: isTicked,
      onTap: row.isInBook ? null : () => context.read<ContactsImportCubit>().toggle(row.phone),
    );
  }
}

class const _ContactsImportRowTile({
  required final ContactsImportRowViewModel row,
  required final bool isFirst,
  required final bool isTicked,
  required final VoidCallback? onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final textTheme = context.textTheme;
    // One node for screen readers: name, number, and whether it is ticked.
    return MergeSemantics(
      child: Semantics(
        checked: isTicked,
        enabled: !row.isInBook,
        child: InkWell(
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: isFirst
                  ? null
                  : Border(top: BorderSide(color: colors.surfaceContainerHighest)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: AppSpacing.sm),
                child: Row(
                  spacing: 14,
                  children: [
                    _CheckBox(isTicked: isTicked, isInBook: row.isInBook),
                    // The tag drops under the number when it does not fit beside it.
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 14,
                        runSpacing: AppSpacing.xs,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row.name,
                                style: textTheme.titleMedium?.copyWith(
                                  color: row.isInBook ? colors.onSurfaceVariant : null,
                                ),
                              ),
                              Text(
                                formatPhone(row.phone),
                                style: textTheme.labelMedium?.copyWith(
                                  fontFamily: AppFonts.mono,
                                  fontWeight: FontWeight.w400,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          if (row.isInBook)
                            StatusTag(
                              label: context.l10n.contactsImportInBook,
                              background: context.appColors.laterBackground,
                              foreground: context.appColors.laterForeground,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class const _CheckBox({
  required final bool isTicked,
  required final bool isInBook,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isInBook
            ? colors.surfaceContainerHighest
            : isTicked
            ? colors.primary
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppRadius.tag),
        border: Border.all(
          color: isInBook ? colors.outlineVariant : colors.primary,
          width: 1.5,
        ),
      ),
      child: SizedBox.square(
        dimension: 24,
        child: isTicked ? Icon(Icons.check, size: 18, color: colors.onPrimary) : null,
      ),
    );
  }
}
