class Expense {
  final int? id;
  final String date;
  final String description;
  final double amount;
  final String? category;

  Expense({
    this.id,
    required this.date,
    required this.description,
    required this.amount,
    this.category,
  });

  factory Expense.fromMap(Map<String, dynamic> map) {
    return Expense(
      id: map['id'] as int?,
      date: map['date'] as String,
      description: map['description'] as String,
      amount: (map['amount'] as num).toDouble(),
      category: map['category'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'description': description,
      'amount': amount,
      'category': category,
    };
  }
}
