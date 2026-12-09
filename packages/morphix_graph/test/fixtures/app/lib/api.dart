enum Currency { brl, usd }

class Money {
  const Money(this.cents, {required this.currency});
  final int cents;
  final Currency currency;
}

class Item {
  Item({required this.id, required this.title, required this.price, this.note});
  final String id;
  final String title;
  final Money price;
  final String? note;
}

abstract class Auditable {
  String get auditId;
}

abstract class CartApi implements Auditable {
  Future<List<Item>> items(String cartId, {int limit = 20});
  Future<Item> itemById(String id);
  Future<void> clear();
  Stream<int> count();
  Item? find(String id);
  Map<String, Money> totals();
  bool get isOpen;
  DateTime get updatedAt;
  void touch();
  T generic<T>(T value);
  set label(String value);
}
