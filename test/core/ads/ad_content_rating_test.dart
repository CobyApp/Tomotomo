import 'dart:io';

import 'package:aichat/core/ads/ad_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Google Play removed this app on 2025-06-17 — "Families Policy Requirements:
/// Ad Content", because the ad content was not consistent with the app's content
/// rating. The app requested ads with no configuration at all, so AdMob could
/// fill an ad rated above a 3+ app. These tests pin the fix, because the cost of
/// losing it again is the listing.
void main() {
  test('ads are capped at the rating a 3+ app can host', () {
    expect(AdConfig.requestConfiguration.maxAdContentRating, 'G');
    expect(MaxAdContentRating.g, 'G');
  });

  test('ad requests declare the app is not directed at children', () {
    // Matches the Play target-age declaration of 13 and up. `unspecified` (-1)
    // would leave it to AdMob to guess what the listing already answers.
    expect(
      AdConfig.requestConfiguration.tagForChildDirectedTreatment,
      TagForChildDirectedTreatment.no,
    );
  });

  test('the configuration is applied before the first ad is requested', () {
    // Read as source rather than run: MobileAds is a singleton talking over a
    // platform channel, so nothing in a unit test can observe the real call
    // order — and the order is the whole point. An ad loaded before the
    // configuration lands is exactly the ad that got the app removed.
    final source = File(
      'lib/core/ads/rewarded_ad_service.dart',
    ).readAsStringSync();
    final configured = source.indexOf('updateRequestConfiguration');
    final requested = source.indexOf('RewardedAd.load(');
    expect(configured, greaterThan(-1), reason: 'the request config was dropped');
    expect(requested, greaterThan(-1));
    expect(configured, lessThan(requested));
  });
}
