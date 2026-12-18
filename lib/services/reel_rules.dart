/// Deterministic business rules for 8-second Video Reels:
/// - Each reel clip is capped at 8 seconds (8,000 ms).
/// - A user may like the same reel multiple times across different days,
///   with at most 1 like recorded per calendar day.
/// - A user may watch a reel unlimited times per day, while view counting
///   caps at 5 counted views per reel per calendar day.
class ReelRules {
  static const int maxReelDurationSeconds = 8;
  static const int maxReelDurationMs = maxReelDurationSeconds * 1000;
  static const int maxDailyLikesPerReel = 1;
  static const int maxDailyCountedViewsPerReel = 5;

  /// Formats a local calendar date key as `YYYY-MM-DD`.
  static String localDateKey(DateTime dt) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Evaluates whether a like can be added on [dateKey] given the set of
  /// previous dates on which this reel was liked.
  static ({bool allowed, int newTotalLikes}) evaluateDailyLike({
    required Set<String> likedDates,
    required String dateKey,
    required int currentTotalLikes,
  }) {
    if (likedDates.contains(dateKey)) {
      return (allowed: false, newTotalLikes: currentTotalLikes);
    }
    return (allowed: true, newTotalLikes: currentTotalLikes + 1);
  }

  /// Evaluates whether a new view on [dateKey] should be counted, respecting
  /// the strict 5-views-per-day cap.
  static ({bool counted, int newDailyCount, int newTotalViews}) evaluateDailyView({
    required int currentDailyCount,
    required int currentTotalViews,
  }) {
    if (currentDailyCount >= maxDailyCountedViewsPerReel) {
      return (
        counted: false,
        newDailyCount: currentDailyCount,
        newTotalViews: currentTotalViews,
      );
    }
    return (
      counted: true,
      newDailyCount: currentDailyCount + 1,
      newTotalViews: currentTotalViews + 1,
    );
  }

  /// Clamps a reel playback duration to the 8-second reel format.
  static int clampReelDurationMs(int rawMs) {
    if (rawMs <= 0) return maxReelDurationMs;
    if (rawMs > maxReelDurationMs) return maxReelDurationMs;
    return rawMs;
  }
}
