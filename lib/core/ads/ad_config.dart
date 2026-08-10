import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Rewarded-ad economy and unit ids.
///
/// The real ids arrive as compile-time `--dart-define` values from CI, not from a
/// bundled `.env`. An asset ships inside the app and is trivially extractable
/// from an IPA or AAB, so it is the wrong place for anything that is meant to be
/// configuration — and the previous `.env` template still documented Gemini and
/// Supabase keys the app has not used since it went fully on-device, one paste
/// away from publishing a real key.
///
/// Falling back to Google's public test unit ids keeps development working with
/// no AdMob account. In a release build that fallback means real ads never
/// serve, so [usingTestAdUnits] reports it instead of failing silently.
class AdConfig {
  static const int pointsPerAd = 50;
  /// Daily cap on rewarded ads.
  ///
  /// Not unlimited on purpose: AdMob stops filling requests for a user who keeps
  /// asking, so "no cap" becomes "the button silently fails", and grinding ads for
  /// currency is the pattern invalid-traffic rules exist for. Ten covers 100 chat
  /// replies a day, which is far past normal use.
  static const int maxAdsPerDay = 10;

  /// Free points granted on the first launch of each day, with no ad.
  ///
  /// The wallet is the one thing in this offline app that needed the network:
  /// below the cost of one reply, the core feature was locked and the only top-up
  /// was a rewarded ad. This keeps a plane or a dead zone usable.
  static const int dailyFreePoints = 50;

  /// Google-provided public rewarded TEST unit ids.
  static const String _testAndroid = 'ca-app-pub-3940256099942544/5224354917';
  static const String _testIos = 'ca-app-pub-3940256099942544/1712485313';

  static const String _definedIos = String.fromEnvironment(
    'ADMOB_REWARDED_IOS',
  );
  static const String _definedAndroid = String.fromEnvironment(
    'ADMOB_REWARDED_ANDROID',
  );

  static String get _defined => Platform.isIOS ? _definedIos : _definedAndroid;

  static String get rewardedUnitId {
    if (kDebugMode || _defined.isEmpty) {
      return Platform.isIOS ? _testIos : _testAndroid;
    }
    return _defined;
  }

  /// True when the app is serving Google's test ads, which earn nothing. Expected
  /// in debug; in a release build it means the `--dart-define` was not passed.
  static bool get usingTestAdUnits => kDebugMode || _defined.isEmpty;

  /// The ceiling on what AdMob is allowed to fill, applied before the first
  /// request.
  ///
  /// Google Play removed the app on 2025-06-17 under "Families Policy
  /// Requirements: Ad Content" — *the ad content in your app is not consistent
  /// with the app's content rating*. The store rating is the lowest one there is
  /// (ESRB E / PEGI 3 / USK 0 / IARC 3+) while nothing in the app capped what
  /// AdMob could serve, so an ad rated above the app was eligible to appear in
  /// it. [maxAdContentRating] closes that at the request level: G is the only
  /// rating an ad can carry, which is what a 3+ app can host.
  ///
  /// [tagForChildDirectedTreatment] answers `no` to match the Play declaration,
  /// which targets 13 and up. It has to be answered rather than left
  /// unspecified: this is an on-device generative-AI chat app, so "not directed
  /// at children" is a claim the listing makes and the ad request should make
  /// the same one.
  static RequestConfiguration get requestConfiguration => RequestConfiguration(
    maxAdContentRating: MaxAdContentRating.g,
    tagForChildDirectedTreatment: TagForChildDirectedTreatment.no,
  );
}
