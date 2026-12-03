import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/src/planner/day_plan.dart';
import 'package:rewizyta_models/src/planner/free_slots.dart';
import 'package:rewizyta_models/src/planner/road_distance.dart';

/// How many days from today booking proposals look at: the TRD's two weeks.
const proposalWindowDays = 14;

/// A day the booking sheet suggests for a client.
final class const DayProposal({
  /// A local calendar day (local midnight).
  required final DateTime date,

  /// Estimated road km from the client to the nearest stop of that day.
  required final double km,
}) with Equatable {
  @override
  List<Object?> get props => [date, km];
}

/// The days to suggest when booking client [clientId] at [location]
/// (docs/TRD.md, "Day planning", "Proposals"), nearest first.
///
/// [plans] are consecutive local days from [firstDay]; only the first
/// [proposalWindowDays] count. A day qualifies when it still has a free slot
/// after [now] and at least one located stop of another client: empty days
/// are not proposed, because without a home (M7) they have no distance. The
/// client's own stops never count as a stop, so a day does not win at 0 km
/// for the client's own booking or a visit already done or missed there; they
/// still take their slot, except [ownAppointmentId], the open booking, which
/// is being moved. A day's distance is the [roadKm] to its nearest located
/// stop of another client (done and no-show stops count, the technician was
/// there). Ties go to the earlier day; at most three. A client without
/// coordinates gets none.
List<DayProposal> proposeDays({
  required String clientId,
  required LatLng? location,
  required DateTime firstDay,
  required List<DayPlan> plans,
  required DateTime now,
  String? ownAppointmentId,
}) {
  if (location == null) return const [];
  final proposals = <DayProposal>[];
  for (final (index, plan) in plans.take(proposalWindowDays).indexed) {
    final day = DateTime(firstDay.year, firstDay.month, firstDay.day + index);
    final distances = [
      for (final stop in plan.stops)
        if (stop.client.id != clientId)
          if (stop.location case final to?) roadKm(location, to),
    ];
    if (distances.isEmpty) continue;
    final slots = freeSlots(
      day: day,
      settings: plan.settings,
      taken: [
        for (final stop in plan.stops)
          if (stop.appointment.id != ownAppointmentId) stop.appointment,
      ],
      notBefore: now,
    );
    if (slots.isEmpty) continue;
    proposals.add(DayProposal(date: day, km: distances.reduce((a, b) => a < b ? a : b)));
  }
  proposals.sort((a, b) {
    final byKm = a.km.compareTo(b.km);
    return byKm != 0 ? byKm : a.date.compareTo(b.date);
  });
  return proposals.take(3).toList();
}
