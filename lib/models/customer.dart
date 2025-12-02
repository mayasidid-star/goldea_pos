class Customer {
  final int? id;
  final String name;
  final String phone;
  final String address;

  Customer({
    this.id,
    required this.name,
    required this.phone,
    required this.address,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'address': address,
    };
  }

  factory Customer.fromMap(Map<String, dynamic> m) {
    return Customer(
      id: m['id'] as int?,
      name: m['name'] ?? '',
      phone: m['phone'] ?? '',
      address: m['address'] ?? '',
    );
  }
}
