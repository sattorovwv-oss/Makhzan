import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'auth.dart';

enum BillingState { idle, loading, unavailable, noProducts, ready, pending, error }

/// Google Play Billing for "Makhzan Pro".
///
/// `profiles.is_pro` is NEVER set from the client. After a purchase the token
/// is sent to the Supabase Edge Function [AppConfig.verifyPurchaseFunction],
/// which validates it with the Google Play Developer API and flips is_pro.
/// The purchase is acknowledged (completePurchase) only after that succeeds,
/// so an unverified purchase is re-delivered on "Restore purchases".
class BillingService extends ChangeNotifier {
  BillingService._();
  static final BillingService instance = BillingService._();

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  BillingState state = BillingState.idle;
  List<ProductDetails> products = [];
  String? lastError; // 'verify' | store message

  Future<void> init() async {
    _sub ??= _iap.purchaseStream.listen(_onPurchases, onError: (Object e) {
      lastError = e.toString();
      state = BillingState.error;
      notifyListeners();
    });
  }

  Future<void> loadProducts() async {
    state = BillingState.loading;
    notifyListeners();
    try {
      if (!await _iap.isAvailable()) {
        state = BillingState.unavailable;
      } else {
        final r = await _iap.queryProductDetails(AppConfig.proProductIds);
        products = [...r.productDetails]..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
        state = products.isEmpty ? BillingState.noProducts : BillingState.ready;
      }
    } catch (e) {
      lastError = e.toString();
      state = BillingState.unavailable;
    }
    notifyListeners();
  }

  Future<void> buy(ProductDetails p) async {
    final uid = AuthService.instance.user?.id;
    lastError = null;
    state = BillingState.pending;
    notifyListeners();
    try {
      // Subscriptions are bought through buyNonConsumable on Android.
      await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p, applicationUserName: uid));
    } catch (e) {
      lastError = e.toString();
      state = BillingState.ready;
      notifyListeners();
    }
  }

  Future<void> restore() async {
    lastError = null;
    state = BillingState.pending;
    notifyListeners();
    try {
      await _iap.restorePurchases(applicationUserName: AuthService.instance.user?.id);
    } catch (e) {
      lastError = e.toString();
    }
    // restore results arrive via purchaseStream; also re-read the profile.
    await AuthService.instance.refreshProfile();
    if (state == BillingState.pending) state = products.isEmpty ? BillingState.noProducts : BillingState.ready;
    notifyListeners();
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.pending:
          state = BillingState.pending;
        case PurchaseStatus.error:
          lastError = p.error?.message;
          state = BillingState.ready;
        case PurchaseStatus.canceled:
          state = BillingState.ready;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final ok = await _verify(p);
          if (ok && p.pendingCompletePurchase) await _iap.completePurchase(p);
          if (!ok) lastError = 'verify';
          await AuthService.instance.refreshProfile();
          state = BillingState.ready;
      }
      notifyListeners();
    }
  }

  Future<bool> _verify(PurchaseDetails p) async {
    try {
      final res = await Supabase.instance.client.functions.invoke(AppConfig.verifyPurchaseFunction, body: {
        'productId': p.productID,
        'purchaseToken': p.verificationData.serverVerificationData,
        'source': p.verificationData.source,
      });
      final data = res.data;
      return res.status == 200 && (data is Map ? data['is_pro'] == true || data['ok'] == true : true);
    } catch (e) {
      debugPrint('verify-purchase failed: $e');
      return false;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
