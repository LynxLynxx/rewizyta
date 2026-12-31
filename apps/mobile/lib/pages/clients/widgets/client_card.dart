import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/export_button.dart';
import 'package:rewizyta/pages/clients/widgets/client_card_header.dart';
import 'package:rewizyta/pages/clients/widgets/client_equipment_card.dart';
import 'package:rewizyta/pages/clients/widgets/client_history_section.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The body of the client card: a spinner until the client loads.
class const ClientCard({super.key, required final ValueChanged<String> onExport})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final client = context.select<ClientDetailCubit, ClientDetailViewModel?>(
      (cubit) => cubit.state.client,
    );
    if (client == null) return const Center(child: CircularProgressIndicator());
    return _ClientCard(
      client: client,
      onExport: () => onExport(client.id),
      onDelete: () => context.read<ClientDetailCubit>().deleteClient(),
    );
  }
}

class const _ClientCard({
  required final ClientDetailViewModel client,
  required final VoidCallback onExport,
  required final VoidCallback onDelete,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    final muted = context.colorScheme.onSurfaceVariant;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.lg,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverClientCardHeader(client: client),
              if (client.equipment.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: SectionLabel(
                    text: l10n.clientEquipment,
                    color: muted,
                    padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
                  ),
                ),
                SliverList.builder(
                  itemCount: client.equipment.length,
                  itemBuilder: (context, index) {
                    final item = client.equipment[index];
                    return ClientEquipmentCard(key: ValueKey(item.id), equipment: item);
                  },
                ),
              ],
              if (client.note != null)
                SliverList.list(
                  children: [
                    SectionLabel(
                      text: l10n.clientNote,
                      color: muted,
                      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
                    ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Text(client.note!, style: textTheme.bodyMedium),
                      ),
                    ),
                  ],
                ),
              SliverClientHistory(client: client),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.lg),
                  child: ExportButton(
                    label: l10n.clientExport,
                    lead: l10n.clientExportLead,
                    onPressed: onExport,
                    outlined: true,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.lg),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      style: TextButton.styleFrom(foregroundColor: context.colorScheme.error),
                      onPressed: onDelete,
                      child: Text(l10n.clientDelete),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
