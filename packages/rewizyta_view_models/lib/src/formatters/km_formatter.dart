/// Km as Dziś shows them: one decimal, comma (`18.46` → `18,5`, `3` →
/// `3,0`). No unit: the l10n string carries "km".
String formatKm(double km) => km.toStringAsFixed(1).replaceAll('.', ',');
