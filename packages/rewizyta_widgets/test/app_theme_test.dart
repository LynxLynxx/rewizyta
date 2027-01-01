import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

void main() {
  group('AppTheme.light', () {
    final theme = AppTheme.light();

    test('uses the design tokens', () {
      expect(theme.colorScheme.primary, const Color(0xFF1D1C1A));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF6F4EF));
      expect(theme.textTheme.bodyLarge?.fontFamily, AppFonts.sans);
    });

    test('gives component themes the app font', () {
      expect(theme.appBarTheme.titleTextStyle?.fontFamily, AppFonts.sans);
      expect(theme.listTileTheme.subtitleTextStyle?.fontFamily, AppFonts.sans);
      expect(
        theme.filledButtonTheme.style?.textStyle?.resolve({})?.fontFamily,
        AppFonts.sans,
      );
    });

    test('S472: a switch that is off stands out from the page, white and its thumb', () {
      double contrast(Color a, Color b) {
        final [low, high] = [a.computeLuminance(), b.computeLuminance()]..sort();
        return (high + 0.05) / (low + 0.05);
      }

      final track = theme.switchTheme.trackColor!;
      final off = track.resolve({})!;
      final thumb = theme.switchTheme.thumbColor!.resolve({})!;

      for (final other in [theme.scaffoldBackgroundColor, const Color(0xFFFFFFFF), thumb]) {
        expect(contrast(off, other), greaterThanOrEqualTo(3));
      }
      expect(track.resolve({WidgetState.selected}), const Color(0xFF3D8B55));
      expect(theme.colorScheme.outline, const Color(0xFFA8A296));
    });

    test('registers AppColors', () {
      final colors = theme.extension<AppColors>()!;
      expect(colors.accent, const Color(0xFFEE8A3A));
      expect(colors.overdueForeground, const Color(0xFF8E2A1B));
    });
  });

  group('AppColors', () {
    final colors = AppTheme.light().extension<AppColors>()!;
    const black = Color(0xFF000000);

    test('copyWith replaces only the given field', () {
      final copy = colors.copyWith(accent: black);
      expect(copy.accent, black);
      expect(copy.text2, colors.text2);
    });

    test('lerp interpolates every field and keeps itself without another', () {
      final other = colors.copyWith(accent: black, doneForeground: black);
      expect(colors.lerp(other, 1).accent, black);
      expect(colors.lerp(other, 1).doneForeground, black);
      expect(colors.lerp(other, 0).accent, colors.accent);
      expect(colors.lerp(null, 0.5), same(colors));
    });
  });
}
