import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// [child], the current tab, with "Bez zasięgu. Wszystko działa." above it
/// while the phone is offline (`docs/APP_FLOW.md`, "Cross-cutting behaviour").
class const OfflineBanner({super.key, required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocSelector<ConnectionCubit, AppConnectionState, ({bool isOffline, int pendingCount})>(
      selector: (state) => (isOffline: state.isOffline, pendingCount: state.pendingCount),
      // The same tree online and offline, so the tab keeps its state.
      builder: (context, connection) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (connection.isOffline)
            _Banner(pendingCount: connection.pendingCount)
          else
            const SizedBox.shrink(),
          Expanded(
            // The banner already clears the status bar.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: connection.isOffline,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class const _Banner({required final int pendingCount}) extends StatelessWidget {
  static const double _inset = AppSpacing.sm + AppSpacing.xs;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final style = context.textTheme.bodySmall?.copyWith(
      fontSize: 13,
      color: colors.onInverseSurface,
    );
    // The page's app bar no longer reaches the status bar, so the banner asks
    // for the dark icons on paper; an offline start would have white ones.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: colors.surface.withValues(alpha: 0),
        statusBarBrightness: Brightness.light,
        statusBarIconBrightness: Brightness.dark,
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(_inset, AppSpacing.xs, _inset, 0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.inverseSurface,
              borderRadius: BorderRadius.circular(AppRadius.inline),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _inset, vertical: AppSpacing.sm),
              // The count goes under the text when large type leaves no room.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: AppSpacing.sm,
                children: [
                  // Read aloud when the banner appears. The count is its own
                  // node, so a write made offline does not repeat the sentence.
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(context.l10n.offlineBanner, style: style),
                  ),
                  if (pendingCount > 0)
                    Text(
                      context.l10n.offlinePending(pendingCount),
                      style: style?.copyWith(
                        fontFamily: AppFonts.mono,
                        color: context.appColors.accent,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
