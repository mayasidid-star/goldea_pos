class CustomerPayment {
  final int? id;
  final String customerName;
  final double amount;
  final DateTime date;
  final String? note;

  CustomerPayment({
    this.id,
    required this.customerName,
    required this.amount,
    required this.date,
    this.note,
  });

  factory CustomerPayment.fromMap(Map<String, dynamic> map) {
    return CustomerPayment(
      id: map['id'] as int?,
      customerName: map['customer_name'] as String,
      amount: (map['amount'] as num).toDouble(),
      date: DateTime.tryParse(map['date'] as String) ?? DateTime.now(),
      note: map['note'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'customer_name': customerName,
      'amount': amount,
      'date': date.toIso8601String(),
      'note': note,
    };
  }
}
