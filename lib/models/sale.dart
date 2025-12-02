class Sale {
  final int? id;
  final String date;
  final double total;
  final double discount;
  final double netTotal;
  final int? userId;

  Sale({
    this.id,
    required this.date,
    required this.total,
    required this.discount,
    required this.netTotal,
    this.userId,
  });

  factory Sale.fromMap(Map<String, dynamic> map) {
    return Sale(
      id: map['id'] as int?,
      date: map['date'] as String,
      total: (map['total'] as num).toDouble(),
      discount: (map['discount'] as num).toDouble(),
      netTotal: (map['net_total'] as num).toDouble(),
      userId: map['user_id'] as int?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'total': total,
      'discount': discount,
      'net_total': netTotal,
      'user_id': userId,
    };
  }
}
