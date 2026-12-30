/// The `updated_at` for a change to a row last stamped [previous]: [now], or
/// just past [previous] when the row is ahead of this clock. sync_push
/// applies only a strictly newer one.
DateTime stampAfter(DateTime previous, DateTime now) =>
    now.isAfter(previous) ? now : previous.add(const Duration(microseconds: 1));
