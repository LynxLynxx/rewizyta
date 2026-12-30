import 'package:equatable/equatable.dart';
import 'package:rewizyta_blocs/src/common/list_status.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Single-class shape: the month's numbers and the two arrows are shown at
/// once. [summary] is null until the first data arrives.
final class const MonthSummaryState({
  final MonthSummaryViewModel? summary,

  /// An earlier month has visits to go back to.
  final bool canGoPrevious = false,

  /// The shown month is before the current one.
  final bool canGoNext = false,
  final ListStatus status = ListStatus.loading,
}) with Equatable {
  @override
  List<Object?> get props => [summary, canGoPrevious, canGoNext, status];

  @override
  String toString() =>
      'MonthSummaryState(month: ${summary?.month}, previous: $canGoPrevious, '
      'next: $canGoNext, status: $status)';
}
