import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Nowa branża": pops with the trimmed name. Its one rule (a name) lives here
/// rather than in a cubit's state, a deliberate exception for a single field.
class const TradeSheet({super.key}) extends StatefulWidget {
  @override
  State<TradeSheet> createState() => _TradeSheetState();
}

class _TradeSheetState() extends State<TradeSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_name.text.trim());

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      // Lifts the sheet above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.catalogNewTrade, style: context.textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.md),
            LabeledField(
              label: l10n.catalogName,
              child: TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: l10n.catalogNewTradeHint),
              ),
            ),
            ListenableBuilder(
              listenable: _name,
              builder: (context, _) => FilledButton(
                onPressed: _name.text.trim().isEmpty ? null : _save,
                child: Text(l10n.catalogSave),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
