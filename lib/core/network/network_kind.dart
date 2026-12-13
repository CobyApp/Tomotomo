import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Whether the phone is on a metered (mobile data) connection right now.
///
/// The chat engine is a ~2.6 GB download, so the app asks before pulling it
/// over mobile data instead of silently eating the user's data plan.
class NetworkKind {
  NetworkKind._();

  /// Swappable in tests; the real one talks to the platform.
  static Future<bool> Function() isOnMobileData = _isOnMobileData;

  /// Fires with `true` when an unmetered link (Wi-Fi or Ethernet) comes up.
  static Stream<bool> Function() unmeteredChanges = _unmeteredChanges;

  static bool _unmetered(List<ConnectivityResult> r) =>
      r.contains(ConnectivityResult.wifi) ||
      r.contains(ConnectivityResult.ethernet);

  static Future<bool> _isOnMobileData() async {
    try {
      final r = await Connectivity().checkConnectivity();
      return r.contains(ConnectivityResult.mobile) && !_unmetered(r);
    } catch (_) {
      // No plugin (tests) or an unknown answer: don't block the download.
      return false;
    }
  }

  static Stream<bool> _unmeteredChanges() {
    try {
      return Connectivity().onConnectivityChanged.map(_unmetered);
    } catch (_) {
      return const Stream<bool>.empty();
    }
  }
}
