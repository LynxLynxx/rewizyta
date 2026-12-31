import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// An action that needs the server. Offline, [builder] gets null instead of
/// [onPressed], so its button is disabled, and `errorOffline` stands under it.
class const NeedsInternet({
  super.key,
  required final VoidCallback? onPressed,
  required final Widget Function(VoidCallback? onPressed) builder,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isOffline = context.select<ConnectionCubit, bool>((cubit) => cubit.state.isOffline);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        builder(isOffline ? null : onPressed),
        if (isOffline)
          Text(
            context.l10n.errorOffline,
            style: context.textTheme.bodySmall?.copyWith(color: context.colorScheme.error),
          ),
      ],
    );
  }
}
