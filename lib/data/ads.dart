import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yandex_mobileads/mobile_ads.dart';

/// Outcome of a rewarded-ad attempt.
enum AdOutcome {
  rewarded, // user watched the ad → grant
  unavailable, // ad failed to load / show / timed out → grant anyway (never block)
  skipped, // user closed the ad before the reward → don't grant
}

/// Yandex Advertising Network — rewarded ads.
class AdsService {
  AdsService._();
  static final AdsService instance = AdsService._();

  static const rewardedUnitId = 'R-M-20534554-1';
  static const _loadTimeout = Duration(seconds: 12);

  bool _initialized = false;
  RewardedAdLoader? _loader;

  Future<void> init() async {
    if (_initialized) return;
    try {
      await YandexAds.initialize();
      _initialized = true;
    } catch (e) {
      debugPrint('Yandex Mobile Ads init failed: $e');
    }
  }

  /// Loads and shows one rewarded ad. Network problems never block the user:
  /// they return [AdOutcome.unavailable], which callers treat as "grant".
  Future<AdOutcome> showRewarded() async {
    await init();
    if (!_initialized) return AdOutcome.unavailable;
    RewardedAd? ad;
    try {
      _loader ??= RewardedAdLoader();
      ad = await _loader!
          .loadAd(adRequest: const AdRequest(adUnitId: rewardedUnitId))
          .timeout(_loadTimeout);
    } catch (e) {
      // onAdFailedToLoad (AdRequestError), timeout, no fill, offline…
      debugPrint('Rewarded ad not loaded: $e');
      return AdOutcome.unavailable;
    }

    var rewarded = false;
    var failedToShow = false;
    try {
      await ad.setAdEventListener(
        eventListener: RewardedAdEventListener(
          onRewarded: (_) => rewarded = true,
          onAdFailedToShow: (err) {
            failedToShow = true;
            debugPrint('Rewarded ad failed to show: ${err.description}');
          },
        ),
      );
      await ad.show();
      final reward = await ad.waitForDismiss();
      if (reward != null) rewarded = true;
    } catch (e) {
      debugPrint('Rewarded ad error: $e');
      failedToShow = true;
    } finally {
      unawaited(ad.destroy());
    }
    if (rewarded) return AdOutcome.rewarded;
    if (failedToShow) return AdOutcome.unavailable;
    return AdOutcome.skipped;
  }
}
