enum Plan {
  open,
  trial,
  none,
  monthly,
  yearly,
  lifetime;

  static const forSale = [monthly, yearly, lifetime];

  static Plan? ofProduct(String id) =>
      forSale.where((plan) => plan.product == id).firstOrNull;

  String get product => 'auvia_$name';
  bool get isPaid => forSale.contains(this);
  bool get renews => this == monthly || this == yearly;
}
