class CustomerStatementItem {
  final int id;
  final String type; // sale OR payment
  final String date;
  final double amount;
  final String? note;

  CustomerStatementItem({
    required this.id,
    required this.type,
    required this.date,
    required this.amount,
    this.note,
  });
}
