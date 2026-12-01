import 'package:equatable/equatable.dart';

/// What just happened on Dziś, for a toast.
sealed class const TodaySignal() with Equatable {
  @override
  List<Object?> get props => const [];
}

/// "Ułóż trasę najkrócej" wrote the new order: "Trasa ułożona".
final class const RouteOptimised() extends TodaySignal;

/// "Nie było klienta" marked [appointmentId]: a toast whose "Cofnij" plans it
/// again.
final class const NoShowMarked(final String appointmentId) extends TodaySignal {
  @override
  List<Object?> get props => [appointmentId];
}
