import 'package:hive_ce/hive.dart';
import '../../core/ads/ad_config.dart';
import '../../domain/points/point_costs.dart';
import '../../domain/repositories/points_repository.dart';

/// Outcome of a rewarded-ad reward attempt against the daily cap.
class AdRewardOutcome {
  const AdRewardOutcome({
    required this.credited,
    required this.balance,
    required this.remaining,
  });
  final bool credited;
  final int balance;
  final int remaining;
}

/// Local Hive-backed wallet implementing [PointsRepository]. Single-user; no server.
class LocalPointsRepositoryImpl implements PointsRepository {
  LocalPointsRepositoryImpl(this._box);
  final Box _box;

  /// A wallet never written to is a new user's, who starts with
  /// [PointCosts.startingBalance].
  int get _balance =>
      (_box.get('balance') as num?)?.toInt() ?? PointCosts.startingBalance;
  Future<void> _setBalance(int v) => _box.put('balance', v);

  @override
  Future<int> currentBalance() async => _balance;

  /// Grants [AdConfig.dailyFreePoints] the first time this is called on [today].
  ///
  /// Returns the amount actually credited (0 when already claimed), so the caller
  /// can tell the user why their balance changed. Idempotent per day, and safe to
  /// call from more than one place.
  Future<int> claimDailyFreePoints({required String today}) async {
    if ((_box.get('daily_free_date') as String?) == today) return 0;
    await _box.put('daily_free_date', today);
    await _setBalance(_balance + AdConfig.dailyFreePoints);
    return AdConfig.dailyFreePoints;
  }

  @override
  Future<SpendPointsOutcome> spendPoints(int amount, String reason) async {
    if (amount <= 0) {
      return SpendPointsOutcome(ok: true, balance: _balance);
    }
    if (_balance < amount) {
      return SpendPointsOutcome(
        ok: false,
        balance: _balance,
        error: 'insufficient_points',
      );
    }
    await _setBalance(_balance - amount);
    return SpendPointsOutcome(ok: true, balance: _balance);
  }

  /// Credits an arbitrary reward (used by rewarded ads in Phase 3). Returns new balance.
  Future<int> creditReward(int points) async {
    await _setBalance(_balance + points);
    return _balance;
  }

  int get balance => _balance;

  /// Remaining rewarded-ad views left for [today] (resets when the stored date differs).
  int adsRemainingToday({required String today}) {
    final storedDate = _box.get('ad_date') as String?;
    final count = storedDate == today
        ? ((_box.get('ad_count') as num?)?.toInt() ?? 0)
        : 0;
    final rem = AdConfig.maxAdsPerDay - count;
    return rem < 0 ? 0 : rem;
  }

  /// Records a completed rewarded-ad view for [today] and credits the reward if
  /// the daily cap has not been reached yet.
  Future<AdRewardOutcome> recordAdReward({required String today}) async {
    final storedDate = _box.get('ad_date') as String?;
    var count = storedDate == today
        ? ((_box.get('ad_count') as num?)?.toInt() ?? 0)
        : 0;
    if (count >= AdConfig.maxAdsPerDay) {
      return AdRewardOutcome(credited: false, balance: _balance, remaining: 0);
    }
    count += 1;
    // One write, not two: awaiting the date first left a window where a reader
    // saw today's date beside yesterday's count, which would have credited twice
    // and advanced the counter once.
    await _box.putAll({'ad_date': today, 'ad_count': count});
    final bal = await creditReward(AdConfig.pointsPerAd);
    return AdRewardOutcome(
      credited: true,
      balance: bal,
      remaining: AdConfig.maxAdsPerDay - count,
    );
  }
}
