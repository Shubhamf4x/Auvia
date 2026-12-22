import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../auth_service.dart';
import 'plan.dart';
import 'play_shop.dart';

typedef PlanStatus = ({Plan plan, DateTime? until, bool renews});

class PlanService extends ChangeNotifier {
  static final _server = Uri.https('auvia-ai.maxxo-cart.workers.dev', '/plan');
  static const _patience = Duration(seconds: 30);
  static const _pauses = [2, 5, 15];

  final AuthService _auth;
  final Shop Function() _openShop;
  final http.Client _client;

  PlanService(this._auth, {Shop Function()? shop, http.Client? client})
    : _openShop = shop ?? PlayShop.new,
      _client = client ?? http.Client();

  Shop? _shop;
  StreamSubscription<Purchase>? _purchases;
  String? _account;
  Timer? _retry;
  bool _closed = false;
  PlanStatus? status;
  Map<Plan, Offer> offers = {};
  bool busy = false;
  bool looked = false;
  String? message;

  Future<void> start() async {
    _auth.addListener(_onAccount);
    _account = _auth.account?.id;
    await refresh();
  }

  @override
  void dispose() {
    _closed = true;
    _retry?.cancel();
    _auth.removeListener(_onAccount);
    _purchases?.cancel();
    super.dispose();
  }

  void _onAccount() {
    if (_auth.account?.id == _account) return;
    _account = _auth.account?.id;
    status = null;
    message = null;
    busy = false;
    notifyListeners();
    unawaited(refresh());
  }

  String get _owner => sha256.convert(utf8.encode(_account ?? '')).toString();

  Future<int?> _call(String method, {String? token, Object? json}) async {
    final account = _account;
    try {
      Future<http.Response> attempt(bool fresh) async {
        final proof = token ?? await _auth.idToken(fresh: fresh);
        final request = http.Request(method, _server)
          ..headers['Authorization'] = 'Bearer $proof';
        if (json != null) request.body = jsonEncode(json);
        return http.Response.fromStream(
          await _client.send(request).timeout(_patience),
        ).timeout(_patience);
      }

      var response = await attempt(false);
      if (response.statusCode == 401 || response.statusCode == 403) {
        response = await attempt(true);
      }
      if (_account != account) return null;
      if (response.statusCode == 200 && method != 'DELETE') {
        status = _read(jsonDecode(response.body) as Map<String, dynamic>);
        notifyListeners();
      }
      return response.statusCode;
    } catch (error) {
      debugPrint('Plan was not read: ${error.runtimeType}');
      return null;
    }
  }

  static PlanStatus _read(Map<String, dynamic> json) => (
    plan: Plan.values.byName(json['plan'] as String),
    until: switch (json['until']) {
      final int time => DateTime.fromMillisecondsSinceEpoch(time),
      _ => null,
    },
    renews: json['renews'] == true,
  );

  Future<void> refresh([int attempt = 0]) async {
    _retry?.cancel();
    final account = _account;
    if (account == null) return;
    await _call('GET');
    if (_closed || _account != account) return;
    if (status == null && attempt < _pauses.length) {
      _retry?.cancel();
      _retry = Timer(
        Duration(seconds: _pauses[attempt]),
        () => refresh(attempt + 1),
      );
      return;
    }
    final plan = status?.plan;
    if (plan == null || plan == Plan.open || plan == Plan.lifetime) return;
    for (final purchase in await _owned()) {
      if (purchase.owner == _owner && purchase.plan != plan) {
        await _claim(purchase);
      }
    }
  }

  Shop get _connected {
    if (_shop case final shop?) return shop;
    final shop = _shop = _openShop();
    _purchases = shop.purchases.listen(_onPurchase);
    return shop;
  }

  Future<List<Purchase>> _owned() async {
    try {
      return [
        for (final purchase in await _connected.owned())
          if (purchase.plan != null && purchase.result == PurchaseResult.bought)
            purchase,
      ];
    } on PlatformException catch (error) {
      debugPrint('Purchases were not read: ${error.code}');
      return [];
    }
  }

  Future<void> loadOffers() async {
    await _call('GET');
    if (status == null || status!.plan == Plan.open) {
      looked = true;
      notifyListeners();
      return;
    }
    try {
      offers = {
        for (final offer in await _connected.offers()) offer.plan: offer,
      };
    } on PlatformException catch (error) {
      debugPrint('Plans were not read: ${error.code}');
      offers = {};
    }
    looked = true;
    notifyListeners();
  }

  void _show({required bool busy, String? message}) {
    this.busy = busy;
    this.message = message;
    notifyListeners();
  }

  Future<void> buy(Plan plan) async {
    if (busy || _account == null) return;
    _show(busy: true);
    final owned = await _owned();
    final same = owned.where((purchase) => purchase.plan == plan).firstOrNull;
    if (same != null) {
      await _claim(same);
      return;
    }
    final running = owned.where((purchase) => purchase.plan!.renews);
    var opened = false;
    try {
      opened = await _connected.buy(
        plan,
        owner: _owner,
        replacing: plan.renews ? running.firstOrNull : null,
      );
    } on PlatformException catch (error) {
      debugPrint('The purchase did not open: ${error.code}');
    }
    if (!opened) _show(busy: false, message: 'planFailed');
  }

  Future<void> restore() async {
    if (busy) return;
    _show(busy: true);
    final owned = await _owned();
    if (owned.isEmpty) {
      _show(busy: false, message: 'planNothing');
      return;
    }
    for (final purchase in owned) {
      await _claim(purchase);
    }
  }

  void _onPurchase(Purchase purchase) {
    switch (purchase.result) {
      case PurchaseResult.bought when purchase.plan != null:
        unawaited(_claim(purchase));
      case PurchaseResult.pending:
        _show(busy: false, message: 'planPending');
      case PurchaseResult.failed:
        _show(busy: false, message: 'planFailed');
      case PurchaseResult.bought || PurchaseResult.canceled:
        _show(busy: false);
    }
  }

  Future<void> _claim(Purchase purchase) async {
    final answer = await _call(
      'POST',
      json: {'product': purchase.plan!.product, 'token': purchase.token},
    );
    _show(busy: false, message: answer == 200 ? null : 'planFailed');
  }

  Future<void> forget(String token) => _call('DELETE', token: token);
}
