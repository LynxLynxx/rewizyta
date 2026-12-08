import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/pages/catalog/widgets/catalog_body.dart';
import 'package:rewizyta/pages/catalog/widgets/trade_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Usługi i cykle: the trades and their service types, each with its cycle,
/// default price and archive.
class const CatalogPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<CatalogCubit>()..init(),
      child: const CatalogView(),
    );
  }
}

@visibleForTesting
class const CatalogView({super.key}) extends StatefulWidget {
  @override
  State<CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState()
    extends State<CatalogView>
    with
        ErrorHandlerStateMixin<CatalogCubit, CatalogView>,
        SignalHandlerStateMixin<CatalogCubit, CatalogSignal, CatalogView> {
  @override
  void handleSignal(CatalogSignal signal) {
    switch (signal) {
      case CatalogSignal.defaultsRestored:
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.catalogDefaultsRestored)));
    }
  }

  Future<void> _addTrade() async {
    final cubit = context.read<CatalogCubit>();
    final name = await showAppSheet<String>(context, builder: (context) => const TradeSheet());
    if (name != null) await cubit.addTrade(name);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: AppSpacing.xs,
        title: const BackLink(),
      ),
      body: CatalogBody(onAddTrade: _addTrade),
    );
  }
}
