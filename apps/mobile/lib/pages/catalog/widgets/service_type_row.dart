import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/catalog/service_type_sheet.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Przegląd kotła" over "co 12 mies. · 180 zł"; a tap opens its sheet.
class const ServiceTypeRow({
  super.key,
  required final String tradeId,
  required final ServiceTypeViewModel type,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colorScheme.outlineVariant)),
      ),
      child: ListTile(
        title: Text(
          type.localizedName(l10n),
          style: type.isArchived ? TextStyle(color: context.colorScheme.onSurfaceVariant) : null,
        ),
        subtitle: Text(type.details(l10n)),
        onTap: () => ServiceTypeSheet.show(context, tradeId: tradeId, type: type),
      ),
    );
  }
}
