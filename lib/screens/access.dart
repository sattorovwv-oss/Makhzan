import 'package:flutter/material.dart';

import '../data/ads.dart';
import '../state.dart';
import '../widgets/common.dart';

/// The app is free. Tapping "Download" shows a Yandex rewarded ad first and
/// then downloads the book. If the ad fails (no network, no fill, timeout,
/// error) the book is downloaded anyway — the user is never blocked.
Future<void> downloadWithAd(BuildContext context, Future<void> Function() download) async {
  final s = AppScope.read(context);
  toast(context, s.t('adLoading'), icon: Icons.play_circle_outline_rounded);
  final outcome = await AdsService.instance.showRewarded();
  if (!context.mounted) return;
  if (outcome == AdOutcome.unavailable) {
    toast(context, s.t('adUnavailable'), icon: Icons.card_giftcard_rounded);
  }
  await download();
}
