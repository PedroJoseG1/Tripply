import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:in_app_purchase_storekit/store_kit_wrappers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../l10n/tripply_strings.dart';

/// One non-consumable product for all videos on the current store account.
/// Only the display preference is saved locally. Ownership comes from the store.
class WatermarkPurchase extends ChangeNotifier with WidgetsBindingObserver {
  WatermarkPurchase._();

  static final instance = WatermarkPurchase._();
  static const productId = 'tripply_remove_watermark';
  static const _showKey = 'show_watermark_after_purchase';

  final _preferences = SharedPreferencesAsync();
  InAppPurchase? _store;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  ProductDetails? _product;
  bool _owned = false;
  bool _show = false;
  bool _starting = false;
  bool _checking = false;
  bool _refreshQueued = false;
  bool _buying = false;
  bool _pending = false;
  String? _message;

  bool get owned => _owned;
  bool get showWatermark => !_owned || _show;
  bool get busy => _starting || _checking || _buying;
  bool get pending => _pending;
  String? get price => _product?.price;
  String? get message => _message;
  bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> initialize() async {
    if (_starting || _store != null) return;
    if (kIsWeb || (!_ios && defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }
    _starting = true;
    notifyListeners();
    try {
      if (_ios && !await SKRequestMaker.supportsStoreKit2()) {
        _message = tr('La compra requiere iOS 15 o posterior.');
        return;
      }
      final store = InAppPurchase.instance;
      _store = store;
      _subscription = store.purchaseStream.listen(
        _onPurchases,
        onError: (Object error) => _purchaseFailed(),
      );
      WidgetsBinding.instance.addObserver(this);
      try {
        _show = await _preferences.getBool(_showKey) ?? false;
      } catch (_) {
        // A missing preference defaults to hiding the mark after purchase.
      }
      await _refresh(loadProduct: true);
    } catch (_) {
      _purchaseFailed();
    } finally {
      _starting = false;
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) {
      unawaited(_refresh(loadProduct: _product == null));
    }
  }

  Future<void> restore() async {
    if (busy) return;
    if (_store == null) await initialize();
    if (_store != null) await _refresh(restore: true, loadProduct: true);
  }

  Future<void> _refresh({
    bool restore = false,
    bool loadProduct = false,
  }) async {
    final store = _store;
    if (store == null) return;
    if (_checking) {
      _refreshQueued = true;
      return;
    }
    _checking = true;
    _message = null;
    notifyListeners();
    try {
      if (!await store.isAvailable()) {
        _product = null;
        _message = tr('La tienda no está disponible. Inténtalo más tarde.');
        return;
      }
      if (_ios) {
        if (restore) await AppStore().sync();
        await _checkAppleEntitlement();
      } else {
        await _checkGoogleEntitlement(store);
      }
      if (!_owned && (loadProduct || _product == null)) {
        final response = await store.queryProductDetails({productId});
        _product = response.productDetails
            .where((item) => item.id == productId)
            .firstOrNull;
        if (response.error != null || _product == null) {
          _product = null;
          _message = tr('La compra no está disponible en esta tienda.');
        }
      }
      if (restore && !_pending && _message == null) {
        _message = _owned
            ? tr('Compra restaurada.')
            : tr('No hay compras anteriores en esta cuenta.');
      }
    } catch (_) {
      if (!_owned) _product = null;
      _message = tr('No se pudo comprobar la compra. Vuelve a intentarlo.');
    } finally {
      _checking = false;
      notifyListeners();
      if (_refreshQueued) {
        _refreshQueued = false;
        unawaited(_refresh());
      }
    }
  }

  Future<void> _checkAppleEntitlement() async {
    // The StoreKit 2 wrapper only returns verified, current entitlements.
    final transactions = await SK2Transaction.currentEntitlements();
    _owned = transactions.any((item) => item.productId == productId);
    if (!_owned) return;
    _pending = false;
    notifyListeners();
    final unfinished = await SK2Transaction.unfinishedTransactions();
    for (final item in unfinished.where(
      (item) => item.productId == productId,
    )) {
      await SK2Transaction.finish(int.parse(item.id));
    }
  }

  Future<void> _checkGoogleEntitlement(InAppPurchase store) async {
    final play = store
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final response = await play.queryPastPurchases();
    if (response.error != null)
      throw StateError(tr('Google Play no respondió.'));
    final purchases = response.pastPurchases.where(
      (item) => item.productID == productId,
    );
    final purchase = purchases.where((item) {
      final record = item.billingClientPurchase;
      return record.purchaseState == PurchaseStateWrapper.purchased &&
          record.purchaseToken.isNotEmpty &&
          record.signature.isNotEmpty;
    }).firstOrNull;
    _owned = purchase != null;
    _pending =
        !_owned &&
        purchases.any(
          (item) =>
              item.billingClientPurchase.purchaseState ==
              PurchaseStateWrapper.pending,
        );
    if (purchase != null && purchase.pendingCompletePurchase) {
      notifyListeners();
      await store.completePurchase(purchase);
      // The generic API does not expose the Android acknowledgement result.
      final confirmed = await play.queryPastPurchases();
      if (confirmed.error != null ||
          !confirmed.pastPurchases.any(
            (item) =>
                item.productID == productId &&
                item.billingClientPurchase.purchaseToken ==
                    purchase.billingClientPurchase.purchaseToken &&
                item.billingClientPurchase.isAcknowledged,
          )) {
        throw StateError(tr('Google Play no confirmó la compra.'));
      }
    }
  }

  Future<void> buy() async {
    final store = _store;
    final product = _product;
    if (store == null || product == null || busy || _owned || _pending) return;
    _message = null;
    _buying = true;
    notifyListeners();
    try {
      final started = await store.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!started && _buying) _purchaseFailed();
    } catch (_) {
      _purchaseFailed();
    }
  }

  void _onPurchases(List<PurchaseDetails> purchases) {
    for (final item in purchases) {
      // Google Play can omit the ID when the purchase dialog is cancelled.
      if (item.productID != productId && !(_buying && item.productID.isEmpty)) {
        continue;
      }
      _buying = false;
      switch (item.status) {
        case PurchaseStatus.pending:
          _pending = true;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          _pending = false;
          unawaited(_refresh());
        case PurchaseStatus.canceled:
          _pending = false;
          _message = tr('Compra cancelada.');
        case PurchaseStatus.error:
          _purchaseFailed();
      }
      notifyListeners();
    }
  }

  void _purchaseFailed() {
    _buying = false;
    _pending = false;
    _message = tr('No se pudo completar la compra. Inténtalo de nuevo.');
    notifyListeners();
  }

  Future<void> setVisible(bool visible) async {
    if (!_owned || visible == _show) return;
    _show = visible;
    notifyListeners();
    try {
      await _preferences.setBool(_showKey, visible);
    } catch (_) {
      _message = tr('No se pudo guardar la preferencia de la marca de agua.');
      notifyListeners();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
