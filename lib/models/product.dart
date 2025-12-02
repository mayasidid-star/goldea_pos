class Product {
  final int? id;
  final String name;
  final String? barcode;
  final String? category;
  final double price;
  final double? costPrice;
  final double quantity;
  final String? note;

  Product({
    this.id,
    required this.name,
    this.barcode,
    this.category,
    required this.price,
    this.costPrice,
    required this.quantity,
    this.note,
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] as int?,
      name: map['name'] as String,
      barcode: map['barcode'] as String?,
      category: map['category'] as String?,
      price: (map['price'] as num).toDouble(),
      costPrice: map['cost_price'] != null ? (map['cost_price'] as num).toDouble() : null,
      quantity: (map['quantity'] as num).toDouble(),
      note: map['note'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'barcode': barcode,
      'category': category,
      'price': price,
      'cost_price': costPrice,
      'quantity': quantity,
      'note': note,
    };
  }
}
