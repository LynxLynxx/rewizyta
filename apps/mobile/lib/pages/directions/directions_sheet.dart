import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/theme/app_colors.dart';
import 'package:rewizyta/app/theme/app_theme.dart';
import 'package:rewizyta/common/launch_external.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// The link that hands [address] to the maps app: on Android a `geo:` query,
/// which lets the technician pick Google Maps, Waze or another app; on iOS
/// Apple Maps' directions to it. Only the address leaves the app, never the
/// client's name, phone or note.
Uri mapsUri(String address, TargetPlatform platform) {
  final query = Uri.encodeComponent(address);
  return platform == TargetPlatform.iOS
      ? Uri.parse('https://maps.apple.com/?daddr=$query')
      : Uri.parse('geo:0,0?q=$query');
}

/// "Dojazd": a bottom sheet, not a route (`docs/APP_FLOW.md`, "Navigation"),
/// opened from Dziś's next-stop card and the client card. [address] is the
/// client's one-line address (`ul. Polna 3, 37-100 Łańcut`). No cubit: it
/// has no state, only the two hand-offs.
class const DirectionsSheet({super.key, required final String address}) extends StatelessWidget {
  /// On the root navigator, so the sheet covers the tab bar.
  static Future<void> show(BuildContext context, {required String address}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (context) => DirectionsSheet(address: address),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Both actions close the sheet, so the snackbar shows on the screen below.
    void openMaps() {
      launchExternal(context, mapsUri(address, defaultTargetPlatform));
      Navigator.of(context).pop();
    }

    Future<void> copy() async {
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      await Clipboard.setData(ClipboardData(text: address));
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(l10n.directionsAddressCopied)));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.directions, style: context.textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.sm),
          Text(
            address,
            style: context.textTheme.bodyLarge?.copyWith(color: context.appColors.text2),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(onPressed: openMaps, child: Text(l10n.directionsOpenMaps)),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(onPressed: copy, child: Text(l10n.directionsCopyAddress)),
        ],
      ),
    );
  }
}
