import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Whether usage statistics are sent. Takes no room in a build or a session
/// that cannot send them.
class const AnalyticsSwitch({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (canChoose, isGranted) = context.select<AccountCubit, (bool, bool)>(
      (cubit) => (cubit.state.canChooseAnalytics, cubit.state.isAnalyticsGranted),
    );
    if (!canChoose) return const SizedBox.shrink();
    return _AnalyticsSwitch(
      value: isGranted,
      onChanged: (granted) =>
          unawaited(context.read<AccountCubit>().setAnalyticsGranted(granted: granted)),
    );
  }
}

class const _AnalyticsSwitch({
  required final bool value,
  required final ValueChanged<bool> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.l10n.accountAnalytics),
        subtitle: Text(context.l10n.accountAnalyticsHint),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}
