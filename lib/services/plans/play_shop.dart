import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'plan.dart';

typedef Offer = ({Plan plan, String price, double amount});

enum PurchaseResult { bought, pending, canceled, failed }

class Purchase {
  final Plan? plan;
  final String token;
  final String? owner;
  final PurchaseResult result;
  const Purchase({
    this.plan,
    this.token = '',
    this.owner,
    this.result = PurchaseResult.bought,
  });
}

abstract class Shop {
  Stream<Purchase> get purchases;
  Future<List<Offer>> offers();
  Future<List<Purchase>> owned();
  Future<bool> buy(Plan plan, {required String owner, Purchase? replacing});
}

class PlayShop implements Shop {
  final _store = InAppPurchase.instance;
  final _products = <Plan, ProductDetails>{};
  final _owned = <String, GooglePlayPurchaseDetails>{};

  @override
  Stream<Purchase> get purchases =>
      _store.purchaseStream.expand((list) => list.map(_read));

  Purchase _read(PurchaseDetails details) => Purchase(
    plan: Plan.ofProduct(details.productID),
    token: details.verificationData.serverVerificationData,
    owner: details is GooglePlayPurchaseDetails
        ? details.billingClientPurchase.obfuscatedAccountId
        : null,
    result: switch (details.status) {
      PurchaseStatus.purchased ||
      PurchaseStatus.restored => PurchaseResult.bought,
      PurchaseStatus.pending => PurchaseResult.pending,
      PurchaseStatus.canceled => PurchaseResult.canceled,
      PurchaseStatus.error => PurchaseResult.failed,
    },
  );

  @override
  Future<List<Offer>> offers() async {
    if (!await _store.isAvailable()) return [];
    final found = await _store.queryProductDetails({
      for (final plan in Plan.forSale) plan.product,
    });
    _products.clear();
    for (final details in found.productDetails) {
      final plan = Plan.ofProduct(details.id);
      if (plan != null && _isBasePrice(details)) _products[plan] = details;
    }
    return [
      for (final MapEntry(key: plan, value: details) in _products.entries)
        (plan: plan, price: details.price, amount: details.rawPrice),
    ];
  }

  static bool _isBasePrice(ProductDetails details) {
    if (details is! GooglePlayProductDetails) return true;
    final index = details.subscriptionIndex;
    return index == null ||
        details.productDetails.subscriptionOfferDetails?[index].offerId == null;
  }

  @override
  Future<List<Purchase>> owned() async {
    if (!await _store.isAvailable()) return [];
    final found = await _store
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
        .queryPastPurchases();
    _owned.clear();
    for (final details in found.pastPurchases) {
      _owned[details.verificationData.serverVerificationData] = details;
    }
    return found.pastPurchases.map(_read).toList();
  }

  @override
  Future<bool> buy(
    Plan plan, {
    required String owner,
    Purchase? replacing,
  }) async {
    final product = _products[plan];
    if (product == null) return false;
    final old = _owned[replacing?.token];
    return _store.buyNonConsumable(
      purchaseParam: GooglePlayPurchaseParam(
        productDetails: product,
        applicationUserName: owner,
        changeSubscriptionParam: old == null
            ? null
            : ChangeSubscriptionParam(
                oldPurchaseDetails: old,
                replacementMode: ReplacementMode.withTimeProration,
              ),
      ),
    );
  }
}
