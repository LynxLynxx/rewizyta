import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('pl'));

  test('maps the proposal and labels it with the day and the km', () {
    // 9 December 2026 is a Wednesday.
    final vm = BookingProposalViewModel.fromDomain(
      DayProposal(date: DateTime(2026, 12, 9), km: 2.44),
    );

    expect(vm, BookingProposalViewModel(date: DateTime(2026, 12, 9), km: 2.44));
    expect(vm.label(l10n), 'śr 09.12 · 2,4 km');
    expect(vm.spokenLabel(l10n), 'środa 09.12, 2,4 km');
  });
}
