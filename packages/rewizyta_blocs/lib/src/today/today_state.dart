import 'package:equatable/equatable.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Single-class shape: the strip, the selected day and the banner show at once.
final class const TodayState({
  /// Today and the six days after it.
  final List<TodayDayViewModel> days = const [],

  /// Index into [days].
  final int selected = 0,

  /// Overdue clients without an open booking, as of today: the banner.
  final int overdueUnbooked = 0,
  final bool isLoading = true,
}) with Equatable {
  TodayState copyWith({
    List<TodayDayViewModel>? days,
    int? selected,
    int? overdueUnbooked,
    bool? isLoading,
  }) {
    return TodayState(
      days: days ?? this.days,
      selected: selected ?? this.selected,
      overdueUnbooked: overdueUnbooked ?? this.overdueUnbooked,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  @override
  List<Object?> get props => [days, selected, overdueUnbooked, isLoading];

  @override
  String toString() =>
      'TodayState(days: ${days.length}, selected: $selected, '
      'overdueUnbooked: $overdueUnbooked, isLoading: $isLoading)';
}
