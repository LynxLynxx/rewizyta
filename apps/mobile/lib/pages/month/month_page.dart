import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/pages/month/widgets/month_body.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Podsumowanie miesiąca: visits, revenue, weeks and services of one month.
class const MonthPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<MonthSummaryCubit>()..init(),
      child: const MonthView(),
    );
  }
}

@visibleForTesting
class const MonthView({super.key}) extends StatefulWidget {
  @override
  State<MonthView> createState() => _MonthViewState();
}

class _MonthViewState()
    extends State<MonthView>
    with ErrorHandlerStateMixin<MonthSummaryCubit, MonthView> {
  @override
  Widget build(BuildContext context) {
    return const Scaffold(appBar: BackAppBar(), body: MonthBody());
  }
}
