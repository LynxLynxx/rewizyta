import 'package:equatable/equatable.dart';

/// What just happened on Dziś, for a toast.
sealed class const TodaySignal() with Equatable {
  @override
  List<Object?> get props => const [];
}

/// "Ułóż trasę najkrócej" wrote the new order: "Trasa ułożona".
final class const RouteOptimised() extends TodaySignal;
