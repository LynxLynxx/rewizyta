import 'package:equatable/equatable.dart';
import 'package:rewizyta_blocs/src/common/list_status.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Whether the server's automatic reminders go out for this account;
/// [unknown] says nothing either way.
enum AutoReminders() {
  on,
  off,
  unknown,
}

/// Single-class shape: both groups and the read status are shown at once.
final class const DueState({
  /// Most overdue first.
  final List<DueListItemViewModel> overdue = const [],

  /// Due today or within 60 days, soonest first.
  final List<DueListItemViewModel> upcoming = const [],
  final ListStatus status = ListStatus.loading,
  final AutoReminders autoReminders = AutoReminders.unknown,
}) with Equatable {
  int get count => overdue.length + upcoming.length;

  bool get isEmpty => status == ListStatus.ready && count == 0;

  @override
  List<Object?> get props => [overdue, upcoming, status, autoReminders];

  @override
  String toString() =>
      'DueState(overdue: ${overdue.length}, upcoming: ${upcoming.length}, status: $status, '
      'autoReminders: $autoReminders)';
}
