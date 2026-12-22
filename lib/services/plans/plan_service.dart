import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../auth_service.dart';
import 'plan.dart';
import 'play_shop.dart';

typedef PlanStatus = ({Plan plan, DateTime? until, bool renews, bool trial});

class PlanService extends ChangeNotifier {
  static final _server = Uri.https('auvia-ai.maxxo-cart.workers.dev', '/plan');
  static const _patience = Duration(seconds: 30);
  static const _pauses = [2, 5, 15];
  static const _taken = 409;
  static const _offline = Duration(days: 3);
  static const _saved = 'alu_plan';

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
  bool unreachable = false;
  String? message;
  String? problem;

  bool get isAllowed => status != null && status!.plan != Plan.none;

  Future<void> load() async {
    _auth.addListener(_onAccount);
    _account = _auth.account?.id;
    await _recall();
  }

  Future<void> _recall() async {
    final account = _account;
    final saved = (await SharedPreferences.getInstance()).getString(_saved);
    if (saved == null || account != _account || status != null) return;
    final json = jsonDecode(saved) as Map<String, dynamic>;
    if (json['account'] != account) return;
    final last = _read(json);
    final until = last.until;
    if (until != null && DateTime.now().isAfter(until.add(_offline))) return;
    status = last;
    notifyListeners();
  }

  Future<void> _remember(Map<String, dynamic> json) async {
    final kept = {...json, 'account': _account};
    final preferences = await SharedPreferences.getInstance();
    if (json['plan'] == Plan.none.name) {
      await preferences.remove(_saved);
    } else {
      await preferences.setString(_saved, jsonEncode(kept));
    }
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
    if (_auth.account?.id == _account) {
      if (status == null) {
        unreachable = false;
        unawaited(refresh());
      }
      return;
    }
    _account = _auth.account?.id;
    status = null;
    offers = {};
    message = null;
    problem = null;
    busy = false;
    looked = false;
    unreachable = false;
    notifyListeners();
    unawaited(_recall().then((_) => refresh()));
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
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        status = _read(json);
        unreachable = false;
        notifyListeners();
        await _remember(json);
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
    trial: json['trial'] == true,
  );

  Future<void> refresh([int attempt = 0]) async {
    _retry?.cancel();
    final account = _account;
    if (account == null || !_auth.account!.verified) return;
    await _call('GET');
    if (_closed || _account != account) return;
    if (status == null && attempt < _pauses.length) {
      if (!unreachable) {
        unreachable = true;
        notifyListeners();
      }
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

  void _show({required bool busy, String? message, String? problem}) {
    this.busy = busy;
    this.message = message;
    this.problem = problem;
    notifyListeners();
  }

  Future<void> buy(Plan plan) async {
    if (busy || _account == null) return;
    _show(busy: true);
    final owned = await _owned();
    final same = owned.where((purchase) => purchase.plan == plan).firstOrNull;
    if (same != null) {
      final answer = await _claim(same);
      if (answer == 200 || answer == _taken) return;
      _show(busy: true);
    }
    final running = owned.where(
      (purchase) =>
          purchase.plan!.renews &&
          isAllowed &&
          (purchase.owner ?? _owner) == _owner,
    );
    String? problem;
    var opened = false;
    try {
      opened = await _connected.buy(
        plan,
        owner: _owner,
        replacing: plan.renews && same == null ? running.firstOrNull : null,
        chargeNow: plan == Plan.yearly && !(status?.trial ?? false),
      );
    } on PlatformException catch (error) {
      debugPrint('The purchase did not open: ${error.code}');
      problem = error.code;
    }
    if (!opened) {
      _show(busy: false, message: 'planFailed', problem: problem);
    }
  }

  Future<void> restore() async {
    if (busy) return;
    _show(busy: true);
    final owned = await _owned();
    if (owned.isEmpty) {
      _show(busy: false, message: 'planNothing');
      return;
    }
    final answers = [for (final purchase in owned) await _claim(purchase)];
    if (answers.contains(200)) _show(busy: false);
  }

  void _onPurchase(Purchase purchase) {
    switch (purchase.result) {
      case PurchaseResult.bought when purchase.plan != null:
        unawaited(_claim(purchase));
      case PurchaseResult.pending:
        _show(busy: false, message: 'planPending');
      case PurchaseResult.failed:
        _show(busy: false, message: 'planFailed', problem: purchase.problem);
      case PurchaseResult.bought || PurchaseResult.canceled:
        _show(busy: false);
    }
  }

  Future<int?> _claim(Purchase purchase) async {
    final answer = await _call(
      'POST',
      json: {'product': purchase.plan!.product, 'token': purchase.token},
    );
    _show(
      busy: false,
      message: switch (answer) {
        200 => null,
        _taken => 'planOther',
        _ => 'planFailed',
      },
    );
    return answer;
  }

  Future<void> forget(String token) => _call('DELETE', token: token);
}
