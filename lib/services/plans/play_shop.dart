import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'plan.dart';

typedef Offer = ({Plan plan, String price, double amount, int freeDays});

enum PurchaseResult { bought, pending, canceled, failed }

class Purchase {
  final Plan? plan;
  final String token;
  final String? owner;
  final PurchaseResult result;
  final String? problem;
  const Purchase({
    this.plan,
    this.token = '',
    this.owner,
    this.result = PurchaseResult.bought,
    this.problem,
  });
}

abstract class Shop {
  Stream<Purchase> get purchases;
  Future<List<Offer>> offers();
  Future<List<Purchase>> owned();
  Future<bool> buy(
    Plan plan, {
    required String owner,
    Purchase? replacing,
    bool chargeNow,
  });
}

class PlayShop implements Shop {
  final _store = InAppPurchase.instance;
  final _products = <Plan, ProductDetails>{};
  final _trials = <Plan, ProductDetails>{};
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
    problem: details.error?.message.split('.').last,
  );

  @override
  Future<List<Offer>> offers() async {
    if (!await _store.isAvailable()) return [];
    final found = await _store.queryProductDetails({
      for (final plan in Plan.forSale) plan.product,
    });
    _products.clear();
    _trials.clear();
    for (final details in found.productDetails) {
      final plan = Plan.ofProduct(details.id);
      if (plan == null) continue;
      if (_isBasePrice(details)) _products[plan] = details;
      if (_freeDays(details) > 0) _trials[plan] = details;
    }
    return [
      for (final MapEntry(key: plan, value: details) in _products.entries)
        (
          plan: plan,
          price: details.price,
          amount: details.rawPrice,
          freeDays: _freeDays(_trials[plan]),
        ),
    ];
  }

  static SubscriptionOfferDetailsWrapper? _offerOf(ProductDetails? details) {
    if (details is! GooglePlayProductDetails) return null;
    final index = details.subscriptionIndex;
    return index == null
        ? null
        : details.productDetails.subscriptionOfferDetails?[index];
  }

  static bool _isBasePrice(ProductDetails details) =>
      _offerOf(details)?.offerId == null;

  static int _freeDays(ProductDetails? details) {
    final first = _offerOf(details)?.pricingPhases.firstOrNull;
    if (first == null || first.priceAmountMicros > 0) return 0;
    return daysOf(first.billingPeriod);
  }

  static int daysOf(String period) {
    final parts = RegExp(r'^P(\d+)([DWM])$').firstMatch(period);
    if (parts == null) return 0;
    const lengths = {'D': 1, 'W': 7, 'M': 30};
    return int.parse(parts[1]!) * lengths[parts[2]]!;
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
    bool chargeNow = false,
  }) async {
    final old = _owned[replacing?.token];
    final product = (old == null ? _trials[plan] : null) ?? _products[plan];
    if (product == null) return false;
    return _store.buyNonConsumable(
      purchaseParam: GooglePlayPurchaseParam(
        productDetails: product,
        applicationUserName: owner,
        changeSubscriptionParam: old == null
            ? null
            : ChangeSubscriptionParam(
                oldPurchaseDetails: old,
                replacementMode: chargeNow
                    ? ReplacementMode.chargeFullPrice
                    : ReplacementMode.withoutProration,
              ),
      ),
    );
  }
}
