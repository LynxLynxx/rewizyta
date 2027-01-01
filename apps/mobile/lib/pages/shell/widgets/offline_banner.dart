import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/contact_email.dart';
import 'package:rewizyta/common/launch_external.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// [child], the current tab, with a notice above it: that the phone is offline,
/// or else that the server keeps refusing a change (`docs/APP_FLOW.md`,
/// "Cross-cutting behaviour").
class const OfflineBanner({super.key, required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      ConnectionCubit,
      AppConnectionState,
      ({ConnectionBanner banner, int pendingCount})
    >(
      selector: (state) => (banner: state.banner, pendingCount: state.pendingCount),
      // The same tree with and without a notice, so the tab keeps its state.
      builder: (context, connection) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          switch (connection.banner) {
            ConnectionBanner.none => const SizedBox.shrink(),
            ConnectionBanner.offline => _Banner(
              child: _OfflineText(pendingCount: connection.pendingCount),
            ),
            ConnectionBanner.refused => const _Banner(child: _RefusedText()),
          },
          Expanded(
            // The banner already clears the status bar.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: connection.banner != ConnectionBanner.none,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

const double _inset = AppSpacing.sm + AppSpacing.xs;

TextStyle? _textStyle(BuildContext context) => context.textTheme.bodySmall?.copyWith(
  fontSize: 13,
  color: context.colorScheme.onInverseSurface,
);

/// The dark box both notices share, under the status bar.
class const _Banner({required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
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
          child: Material(
            color: colors.inverseSurface,
            borderRadius: BorderRadius.circular(AppRadius.inline),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      ),
    );
  }
}

class const _OfflineText({required final int pendingCount}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final style = _textStyle(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _inset, vertical: AppSpacing.sm),
      // The count goes under the text when large type leaves no room.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.sm,
        children: [
          // Read aloud when the banner appears. The count is its own node, so
          // a write made offline does not repeat the sentence.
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
    );
  }
}

/// The whole notice opens the mail app, so the tap target is not a few letters
/// of a sentence. The address is underlined.
class const _RefusedText() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final style = _textStyle(context);
    final text = context.l10n.syncRejectedBanner(contactEmail);
    final start = text.indexOf(contactEmail);
    final end = start + contactEmail.length;
    return Semantics(
      container: true,
      liveRegion: true,
      link: true,
      child: InkWell(
        onTap: () => launchExternal(
          context,
          Uri(scheme: 'mailto', path: contactEmail),
          failedMessage: context.l10n.mailLaunchFailed(contactEmail),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _inset, vertical: AppSpacing.sm),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: text.substring(0, start)),
                  TextSpan(
                    text: contactEmail,
                    // The theme's decoration colour is ink, invisible here.
                    style: TextStyle(
                      decoration: TextDecoration.underline,
                      decorationColor: style?.color,
                    ),
                  ),
                  TextSpan(text: text.substring(end)),
                ],
              ),
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}
