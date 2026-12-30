/// The `updated_at` for a change to a row last stamped [previous]: [now], or
/// just past [previous] when the row is ahead of this clock. sync_push
/// applies only a strictly newer one. The step is a millisecond to leave room
/// for the server's one-microsecond steps (`redeem_promo()`): a waiting edit
/// must stay newer than a row the server moved that way.
DateTime stampAfter(DateTime previous, DateTime now) =>
    now.isAfter(previous) ? now : previous.add(const Duration(milliseconds: 1));
